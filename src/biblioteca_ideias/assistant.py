"""Pedidos à IA que olham além de um texto: prioridades, triagem, conversa e organização.

Nada é gravado sem um clique: as respostas voltam em backend.aiFinished, e o que a pessoa
confirma é gravado pelas mesmas funções que o app já usa.
"""

from __future__ import annotations

import json
import re
from datetime import date, datetime

from PySide6.QtCore import QObject, Slot

from .storage import TASK_STATES


LIMIT = 60_000

OVERVIEW_PROMPTS = {
    "prioridades": (
        "Olhando todas as empresas e projetos, diga o que fazer agora. Em Markdown: "
        "## Três prioridades (cada uma com o motivo e o primeiro passo), ## O que está travado, "
        "## O que está parado ou esquecido, ## Decisões que não podem esperar. Cite os nomes "
        "como estão no material. Se não houver o que dizer em uma parte, diga isso em uma linha."
    ),
    "triagem": (
        "Faça a triagem das ideias ainda não promovidas. Em Markdown: ## Valem virar projeto "
        "agora, ## Repetidas ou parecidas (diga quais juntar), ## Precisam amadurecer (o que "
        "falta), ## Podem ser arquivadas. Cite os títulos como estão no material e explique em "
        "uma linha cada."
    ),
}

CHAT_PROMPT = (
    "Responda à pergunta usando o material abaixo. Se a resposta não estiver nele, diga isso e "
    "diga o que registrar ou verificar. Seja curto."
)

DUMP_PROMPT = """Organize o texto solto em itens separados. Responda apenas com um array JSON, sem
comentários, em que cada item tem:
"tipo": "ideia", "tarefa", "decisao" ou "documento";
"titulo": curto, até 80 letras;
"texto": o que o texto diz sobre o item, em Markdown (pode ser vazio);
"destino": o nome exato de um dos destinos listados, ou "" se não estiver claro.
Tarefa é algo a fazer em um projeto. Decisão é uma escolha ainda em aberto. Documento é
informação a guardar. O resto é ideia. Não crie nada que não esteja no texto."""

DUMP_KINDS = ("ideia", "tarefa", "decisao", "documento")


# Resumos de um projeto: só leitura.
PROJECT_PROMPTS = {
    "comecar": (
        "Diga qual é a próxima tarefa a fazer neste projeto e por quê, olhando objetivo, prazos, "
        "prioridades e dependências. Em Markdown: ## Comece por (uma tarefa e o primeiro passo), "
        "## Depois (até duas), ## Cuidado com (o que pode travar)."
    ),
    "semana": (
        "Escreva o resumo da semana deste projeto, pronto para mandar a outra pessoa. Em "
        "Markdown: ## O que andou (só o que mudou nos últimos 7 dias), ## O que está travado, "
        "## O que vem a seguir, ## Preciso de. Linguagem simples, sem jargão do aplicativo."
    ),
    "decisoes": (
        "Revise as decisões deste projeto contra a descrição e as tarefas atuais. Diga quais "
        "continuam valendo, quais parecem contrariadas ou ultrapassadas (e por quê), quais "
        "pendentes já podem ser decididas e que decisão está faltando registrar."
    ),
}

BOARD_PROMPTS = {
    "atualizar": (
        "A pessoa contou o que aconteceu. Proponha só as mudanças no quadro que o relato "
        "justifica: concluir ou mover tarefas, registrar prazos e dependências, criar tarefas novas."
    ),
    "organizar": (
        "Organize o quadro: proponha prioridade, prazo (só quando houver base no material), e "
        "do que cada tarefa depende. Não mude estados."
    ),
    "revisar": (
        "Revise o quadro: aponte tarefas repetidas, vagas, grandes demais ou paradas e o que "
        "falta para o objetivo do projeto. Proponha títulos mais claros e as tarefas que faltam."
    ),
}

BOARD_FORMAT = """Responda apenas com um objeto JSON, sem comentários:
{"observacoes": "texto curto em Markdown", "mudancas": [
 {"tarefa": "T1", "estado": "concluida", "prioridade": "alta", "prazo": "AAAA-MM-DD",
  "depende": ["T2"], "titulo": "novo título", "motivo": "uma frase"},
 {"tarefa": "N1", "titulo": "tarefa nova", "descricao": "texto", "motivo": "uma frase"}]}
Use os códigos T1, T2… das tarefas existentes e N1, N2… para as novas. Em cada mudança inclua
só os campos que mudam. Estados: a-fazer, em-andamento, em-revisao, concluida. Prioridades: alta,
media, baixa. "depende" substitui a lista inteira. Se nada precisar mudar, deixe "mudancas" vazia."""

PRIORITY_NAMES = {"alta": "alta", "media": "média", "baixa": "baixa"}


class Assistant(QObject):
    def __init__(self, backend):
        super().__init__(backend)
        self._backend = backend
        self._board: dict[str, dict] = {}  # código -> tarefa como estava no pedido

    def preferences(self, record_id: str) -> list[str]:
        """Instruções permanentes da empresa dona do registro, escritas pela própria pessoa."""
        data = self._backend
        records = {str(item["id"]): item for item in
                   data._ideas + data._companies + data._projects + data._tasks + data._entries}
        record = records.get(record_id)
        for _ in range(3):  # tarefa -> projeto -> empresa
            if record is None:
                return []
            if record.get("status") == "empresas":
                break
            record = records.get(str(record.get("projeto") or record.get("empresa") or ""))
        text = str((record or {}).get("instrucoes_ia") or "").strip()
        return [f"Preferências de quem pede, para esta empresa:\n{text}"] if text else []

    @Slot(str, str, result=bool)
    def setInstructions(self, company_id: str, text: str) -> bool:
        data = self._backend
        company = next((c for c in data._companies if c["id"] == company_id), None)
        if company is None:
            return False
        if company["instrucoes_ia"] == text.strip():
            return True
        return bool(data._save_record(
            "empresas", company_id, str(company["titulo"]), str(company["corpo"]),
            {"instrucoes_ia": text.strip()}, str(company["hash"]), "empresa"))

    @Slot(str, str, result=int)
    def askOverview(self, kind: str, notes: str) -> int:
        material = self._overview(kind) if kind in OVERVIEW_PROMPTS else ""
        if not material:
            return 0
        parts = [OVERVIEW_PROMPTS[kind], f"Hoje é {date.today().isoformat()}.",
                 f"<conteudo>\n{material[:LIMIT]}\n</conteudo>"]
        if notes.strip():
            parts.append(f"Respostas e observações de quem pediu:\n{notes.strip()}")
        return self._backend._ai.ask("\n\n".join(parts), model="opus", timeout_ms=360_000)

    def _overview(self, kind: str) -> str:
        data = self._backend
        names = {str(item["id"]): str(item["titulo"]) for item in data._companies + data._projects}

        def block(label: str, item: dict, size: int) -> str:
            facts = [f"{key}: {item[key]}" for key in ("estado", "prioridade", "prazo")
                     if item.get(key)]
            owner = names.get(str(item.get("projeto") or item.get("empresa") or ""))
            if owner:
                facts.append(f"de: {owner}")
            if item.get("atualizada_em"):
                facts.append(f"mudou em: {str(item['atualizada_em'])[:10]}")
            body = str(item["corpo"]).strip()[:size]
            return f"### {label}: {item['titulo']} ({'; '.join(facts)})\n{body}"

        if kind == "triagem":
            used = {str(item.get("ideia_origem")) for item in data._companies + data._projects}
            ideas = [block(f"Ideia ({item['status']})", item, 800)
                     for item in data._ideas if str(item["id"]) not in used]
            if not ideas:
                return ""
            if names:
                ideas.append("Empresas e projetos que já existem: " + ", ".join(names.values()))
            return "\n\n".join(ideas)
        parts = [block("Empresa", item, 400) for item in data._companies]
        parts += [block("Projeto", item, 400) for item in data._projects]
        parts += [block("Tarefa", item, 200) for item in data._tasks
                  if item.get("estado") != "concluida"]
        parts += [block("Decisão", item, 400) for item in data._entries
                  if item.get("status") == "decisoes" and item.get("estado") == "pendente"]
        return "\n\n".join(parts)

    @Slot(str, "QVariantList", str, result=int)
    def askChat(self, record_id: str, history: list, question: str) -> int:
        material = self._backend._analysis_material(record_id)
        if material is None or not question.strip():
            return 0
        parts = [CHAT_PROMPT, f"<conteudo>\n{material[1]}\n</conteudo>"]
        parts += self.preferences(record_id)
        turns = [f"{turn['quem']}: {turn['texto']}" for turn in history[-10:]]
        if turns:
            parts.append("Conversa até aqui:\n" + "\n\n".join(turns))
        parts.append(f"Pergunta: {question.strip()}")
        return self._backend._ai.ask("\n\n".join(parts))

    @Slot(str, str, result=bool)
    def saveAnalysis(self, record_id: str, answer: str) -> bool:
        """Guarda a análise como documento da empresa ou do projeto."""
        data = self._backend
        project = next((p for p in data._projects if p["id"] == record_id), None)
        record = project or next((c for c in data._companies if c["id"] == record_id), None)
        if record is None or not answer.strip():
            return False
        body = re.sub(r"(?m)^\s*---(DIAGNOSTICO|DIAGNÓSTICO|TAREFAS|PERGUNTAS)---\s*$",
                      lambda match: "# " + match.group(1).capitalize(), answer)
        title = f"Análise de {record['titulo']}, {datetime.now():%d-%m-%Y %Hh%M}"
        return bool(data.saveEntry(
            "documentos", "", title, "" if project else record_id,
            record_id if project else "", body, "", ""))

    @Slot(result="QVariantList")
    def destinations(self) -> list[dict[str, object]]:
        data = self._backend
        companies = {str(c["id"]): str(c["titulo"]) for c in data._companies}
        found: list[dict[str, object]] = [{"id": "", "titulo": "Sem destino", "projeto": False}]
        for project in data._projects:
            owner = companies.get(str(project.get("empresa")), "")
            title = f"{owner} › {project['titulo']}" if owner else str(project["titulo"])
            found.append({"id": project["id"], "titulo": title, "projeto": True})
        found += [{"id": key, "titulo": title, "projeto": False}
                  for key, title in companies.items()]
        return found

    @Slot(str, result=int)
    def askDump(self, text: str) -> int:
        if not text.strip():
            return 0
        places = "\n".join(f"- {place['titulo']}" for place in self.destinations()[1:])
        return self._backend._ai.ask(
            f"{DUMP_PROMPT}\n\nDestinos:\n{places or '(nenhum)'}\n\n"
            f"<conteudo>\n{text.strip()}\n</conteudo>")

    @Slot(str, result="QVariantList")
    def parseDump(self, answer: str) -> list[dict[str, object]]:
        start, end = answer.find("["), answer.rfind("]")
        try:
            raw = json.loads(answer[start:end + 1])
        except ValueError:
            return []
        places = {str(p["titulo"]).casefold(): str(p["id"]) for p in self.destinations()[1:]}
        items = []
        for entry in raw if isinstance(raw, list) else []:
            if not isinstance(entry, dict) or not str(entry.get("titulo") or "").strip():
                continue
            kind = str(entry.get("tipo") or "").casefold().replace("ã", "a")
            items.append({
                "tipo": kind if kind in DUMP_KINDS else "ideia",
                "titulo": str(entry["titulo"]).strip()[:120],
                "texto": str(entry.get("texto") or "").strip(),
                "destino": places.get(str(entry.get("destino") or "").casefold(), ""),
                "marcado": True,
            })
        return items[:40]

    @Slot(str, str, str, str, result=bool)
    def createItem(self, kind: str, title: str, text: str, destination: str) -> bool:
        data = self._backend
        project = next((p for p in data._projects if p["id"] == destination), None)
        company = "" if project else destination
        if kind == "ideia":
            owner = str(project.get("empresa") or "") if project else destination
            return data.createIdea(title, text, owner, "entrada")
        if kind == "tarefa":
            return bool(project) and bool(data.saveTask(
                "", title, destination, "a-fazer", text or data.taskBody, "", []))
        folder = {"decisao": "decisoes", "documento": "documentos"}.get(kind)
        if folder is None or not destination:
            return False
        return bool(data.saveEntry(
            folder, "", title, company, destination if project else "", text, "",
            "pendente" if folder == "decisoes" else ""))

    def _tasks_of(self, project_id: str) -> list[dict]:
        return [t for t in self._backend._tasks if t.get("projeto") == project_id]

    @Slot(str, str, str, result=int)
    def askProject(self, kind: str, project_id: str, notes: str) -> int:
        material = self._backend._analysis_material(project_id)
        if kind not in PROJECT_PROMPTS or material is None:
            return 0
        dates = "\n".join(f"- {t['titulo']}: {t.get('estado')}, mudou em {str(t['atualizada_em'])[:10]}"
                          for t in self._tasks_of(project_id))
        parts = [PROJECT_PROMPTS[kind], f"Hoje é {date.today().isoformat()}.",
                 f"<conteudo>\n{material[1]}\n\nÚltima mudança de cada tarefa:\n{dates}\n</conteudo>"]
        parts += self.preferences(project_id)
        if notes.strip():
            parts.append(f"Respostas e observações de quem pediu:\n{notes.strip()}")
        return self._backend._ai.ask("\n\n".join(parts))

    @Slot(str, str, str, result=int)
    def askBoard(self, mode: str, project_id: str, text: str) -> int:
        """Pede mudanças no quadro. Nada é gravado antes de applyBoard."""
        project = next((p for p in self._backend._projects if p["id"] == project_id), None)
        if mode not in BOARD_PROMPTS or project is None:
            return 0
        if mode == "atualizar" and not text.strip():
            return 0
        tasks = self._tasks_of(project_id)
        self._board = {f"T{number}": task for number, task in enumerate(tasks, 1)}
        codes = {str(task["id"]): code for code, task in self._board.items()}
        lines = []
        for code, task in self._board.items():
            needs = ", ".join(codes[i] for i in task["bloqueada_por"] if i in codes)
            lines.append(
                f"{code} | {task['titulo']} | estado: {task.get('estado')} | prioridade: "
                f"{task.get('prioridade') or '-'} | prazo: {task.get('prazo') or '-'} | depende: "
                f"{needs or '-'} | mudou em: {str(task['atualizada_em'])[:10]}\n"
                f"{str(task['corpo']).strip()[:500]}")
        parts = [BOARD_PROMPTS[mode], BOARD_FORMAT, f"Hoje é {date.today().isoformat()}.",
                 f"<conteudo>\n# Projeto: {project['titulo']}\n{str(project['corpo']).strip()[:4000]}"
                 f"\n\n## Tarefas\n" + ("\n".join(lines) or "(nenhuma)")[:LIMIT] + "\n</conteudo>"]
        parts += self.preferences(project_id)
        if text.strip():
            parts.append(f"Relato ou observações de quem pediu:\n{text.strip()}")
        return self._backend._ai.ask("\n\n".join(parts))

    @Slot(str, result="QVariantMap")
    def parseBoard(self, answer: str) -> dict[str, object]:
        start, end = answer.find("{"), answer.rfind("}")
        try:
            raw = json.loads(answer[start:end + 1])
            raw_changes = list(raw.get("mudancas") or [])
        except (ValueError, TypeError, AttributeError):
            return {"ok": False, "observacoes": "", "mudancas": []}
        states = dict(TASK_STATES)
        entries = [e for e in raw_changes if isinstance(e, dict)]
        titles = {code: str(task["titulo"]) for code, task in self._board.items()}
        titles.update({str(e.get("tarefa")): str(e.get("titulo") or "").strip() for e in entries
                       if str(e.get("tarefa")).startswith("N")})
        changes = []
        for entry in entries[:40]:
            code = str(entry.get("tarefa"))
            task = self._board.get(code)
            title = str(entry.get("titulo") or "").strip()[:120]
            if task is None and not (code.startswith("N") and title):
                continue
            fields: dict[str, object] = {}
            said = []
            if task is not None and title and title != task["titulo"]:
                fields["titulo"] = title
                said.append(f"novo título: {title}")
            state = entry.get("estado")
            if state in states and (task is None or state != task.get("estado")):
                fields["estado"] = state
                said.append(f"estado: {states[state]}")
            priority = entry.get("prioridade")
            if priority in PRIORITY_NAMES and (task is None or priority != task.get("prioridade")):
                fields["prioridade"] = priority
                said.append(f"prioridade {PRIORITY_NAMES[priority]}")
            due = str(entry.get("prazo") or "")
            if re.fullmatch(r"\d{4}-\d{2}-\d{2}", due) and (task is None or due != task.get("prazo")):
                try:
                    said.append(f"prazo {date.fromisoformat(due):%d/%m/%Y}")
                    fields["prazo"] = due
                except ValueError:
                    pass
            if isinstance(entry.get("depende"), list):
                needs = [str(ref) for ref in entry["depende"] if str(ref) in titles and str(ref) != code]
                before = [] if task is None else [
                    ref for ref, other in self._board.items() if other["id"] in task["bloqueada_por"]]
                if sorted(needs) != sorted(before):
                    fields["depende"] = needs
                    said.append("depende de: " + (", ".join(titles[ref] for ref in needs) or "nada"))
            if task is None:
                fields["descricao"] = str(entry.get("descricao") or "").strip()
            elif not fields:
                continue
            changes.append({
                "codigo": code, "nova": task is None,
                "titulo": title if task is None else str(task["titulo"]),
                "resumo": "; ".join(said) or "tarefa nova",
                "motivo": str(entry.get("motivo") or "").strip(),
                "campos": fields, "marcado": True,
            })
        return {"ok": True, "observacoes": str(raw.get("observacoes") or ""), "mudancas": changes}

    @Slot(str, "QVariantList", result="QVariantMap")
    def applyBoard(self, project_id: str, changes: list) -> dict[str, object]:
        """Grava as mudanças marcadas. Tarefa editada depois do pedido não é sobrescrita."""
        data = self._backend
        chosen = [change for change in changes if change.get("marcado")]
        ids = {code: str(task["id"]) for code, task in self._board.items()}
        made, failed = 0, []

        def current(task_id: str) -> dict | None:
            return next((t for t in data._tasks if t["id"] == task_id), None)

        for change in (c for c in chosen if c["nova"]):
            fields = change["campos"]
            created = data.saveTask(
                "", change["titulo"], project_id, fields.get("estado", "a-fazer"),
                fields.get("descricao") or data.taskBody, "", [], None,
                fields.get("prazo"), fields.get("prioridade"))
            if created:
                ids[change["codigo"]] = created
                made += 1
            else:
                failed.append(change["titulo"])
        for change in chosen:
            fields = change["campos"]
            if change["nova"] and not fields.get("depende"):
                continue
            task_id = ids.get(change["codigo"])
            task = current(task_id) if task_id else None
            if task is None:
                if not change["nova"]:
                    failed.append(change["titulo"])
                continue
            # Para tarefa antiga vale o hash do momento do pedido.
            digest = task["hash"] if change["nova"] else self._board[change["codigo"]]["hash"]
            blockers = ([ids[ref] for ref in fields["depende"] if ref in ids]
                        if "depende" in fields else task["bloqueada_por"])
            saved = data.saveTask(
                task_id, task["titulo"] if change["nova"] else fields.get("titulo", task["titulo"]),
                project_id, fields.get("estado") or task["estado"] or "a-fazer", task["corpo"],
                digest, blockers, None, fields.get("prazo"), fields.get("prioridade"))
            if not saved:
                failed.append(change["titulo"])
            elif not change["nova"]:
                made += 1
        self._board = {}
        return {"feitas": made, "falhas": failed}

    @Slot(str, str, str, result=bool)
    def appendToTask(self, task_id: str, text: str, expected_hash: str) -> bool:
        data = self._backend
        task = next((t for t in data._tasks if t["id"] == task_id), None)
        if task is None or not text.strip():
            return False
        body = f"{str(task['corpo']).rstrip()}\n\n{text.strip()}\n"
        return bool(data.saveTask(task_id, task["titulo"], task["projeto"],
                                  task["estado"] or "a-fazer", body, expected_hash,
                                  task["bloqueada_por"]))
