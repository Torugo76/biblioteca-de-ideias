"""Pedidos à IA que olham além de um texto: prioridades, triagem, conversa e organização.

Nada é gravado sem um clique: as respostas voltam em backend.aiFinished, e o que a pessoa
confirma é gravado pelas mesmas funções que o app já usa.
"""

from __future__ import annotations

import json
import re
from datetime import date, datetime

from PySide6.QtCore import QObject, Slot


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


class Assistant(QObject):
    def __init__(self, backend):
        super().__init__(backend)
        self._backend = backend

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
