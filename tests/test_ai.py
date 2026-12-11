from __future__ import annotations

import json
import os
import tempfile
import unittest
from pathlib import Path

from PySide6.QtCore import QCoreApplication, QEventLoop, QTimer

from biblioteca_ideias.backend import Backend


class AiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.app = QCoreApplication.instance() or QCoreApplication([])

    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.backend = Backend(vault=Path(self.temp.name) / "cofre")

    def tearDown(self) -> None:
        self.backend.close()
        self.temp.cleanup()

    def fake(self, script: str) -> None:
        path = Path(self.temp.name) / "claude"
        path.write_text(f"#!/bin/sh\n{script}\n")
        os.chmod(path, 0o700)
        self.backend._ai.executable = str(path)

    def wait(self, start) -> tuple[int, int, bool, str]:
        loop = QEventLoop()
        results: list = []
        self.backend.aiFinished.connect(lambda *args: (results.append(args), loop.quit()))
        request = start()
        QTimer.singleShot(5000, loop.quit)
        loop.exec()
        self.assertEqual(len(results), 1)
        return (request, *results[0])

    def test_prompt_goes_with_linked_context_and_answer_comes_back(self) -> None:
        company = self.backend.saveCompany("", "Acme", "ideia", "Vende pão.\n", "")
        project = self.backend.saveProject("", "Site", company, "em-andamento", "Fazer o site.\n", "", "")
        self.backend.saveTask("", "Comprar domínio", project, "a-fazer", "x", "", [])
        # O falso Claude devolve o que recebeu pela entrada.
        self.fake("cat")
        request, number, ok, text = self.wait(
            lambda: self.backend.askAI("tarefas", project, "Site", "Fazer o site.", "só o essencial"))
        self.assertEqual((number, ok), (request, True))
        for part in ("Empresa: Acme", "Vende pão.", "- Comprar domínio", "<conteudo>", "só o essencial"):
            self.assertIn(part, text)

    def test_analysis_reads_everything_linked_and_is_split(self) -> None:
        company = self.backend.saveCompany("", "Acme", "ideia", "Vende pão.\n", "")
        project = self.backend.saveProject("", "Site", company, "em-andamento", "Fazer o site.\n", "", "")
        other = self.backend.saveCompany("", "Outra", "ideia", "Segredo alheio.\n", "")
        self.backend.saveTask("", "Comprar domínio", project, "a-fazer", "x", "", [])
        self.backend.saveEntry("decisoes", "", "Qual cor?", company, "", "Azul ou verde.", "", "pendente")
        self.fake("cat")
        for record in (project, company):
            _, _, ok, text = self.wait(lambda: self.backend.analyze(record, ""))
            self.assertTrue(ok)
            for part in ("Fazer o site.", "Vende pão.", "Comprar domínio", "Azul ou verde."):
                self.assertIn(part, text)
            self.assertNotIn("Segredo alheio.", text)
            self.backend.aiFinished.disconnect()
        self.assertEqual(self.backend.analyze("nada", ""), 0)
        parts = self.backend.splitAnalysis(
            "## O que é\n\nPão\n\n---DIAGNOSTICO---\nParado.\n---TAREFAS---\n- Abrir\n---PERGUNTAS---\n- Onde?")
        self.assertEqual((parts["descricao"], parts["diagnostico"], parts["tarefas"], parts["perguntas"]),
                         ("## O que é\n\nPão", "Parado.", ["Abrir"], "- Onde?"))
        self.assertTrue(other)

    def test_complete_request_carries_idea_and_can_be_split(self) -> None:
        self.backend.createIdea("Mixer", "## Resumo\n\nVolume por aplicativo.\n")
        idea = self.backend.ideas[0]["id"]
        self.fake("cat")
        _, _, ok, text = self.wait(
            lambda: self.backend.askAI("completo", idea, "Mixer", "## Escopo\n", ""))
        self.assertTrue(ok)
        for part in ("Volume por aplicativo.", "## Escopo", "TODAS as", "---TAREFAS---"):
            self.assertIn(part, text)

    def test_answer_arrives_in_pieces(self) -> None:
        lines = [
            '{"type":"system","subtype":"init"}',
            '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"Olá "}}}',
            '{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"mundo"}}}',
            '{"type":"result","is_error":false,"result":"Olá mundo"}',
        ]
        self.fake("cat >/dev/null\n" + "\n".join(f"echo '{line}'; sleep 0.1" for line in lines))
        pieces: list = []
        self.backend.aiProgress.connect(lambda number, text: pieces.append(text))
        _, _, ok, text = self.wait(lambda: self.backend.askAI("criticar", "", "a", "b", ""))
        self.assertEqual((ok, text), (True, "Olá mundo"))
        self.assertIn("Olá ", pieces)
        self.backend.aiFinished.disconnect()
        self.fake("""cat >/dev/null; echo '{"type":"result","is_error":true,"result":"limite"}'""")
        _, _, ok, _ = self.wait(lambda: self.backend.askAI("criticar", "", "a", "b", ""))
        self.assertFalse(ok)

    def test_company_instructions_go_with_requests(self) -> None:
        company = self.backend.saveCompany("", "Acme", "ideia", "Pão.\n", "")
        project = self.backend.saveProject("", "Site", company, "em-andamento", "x\n", "", "")
        task = self.backend.saveTask("", "Logo", project, "a-fazer", "y", "", [])
        self.assertTrue(self.backend.assistant.setInstructions(company, "Tom informal.\n---\nSem gírias."))
        self.assertEqual(self.backend.companies[0]["instrucoes_ia"], "Tom informal.\n---\nSem gírias.")
        self.assertEqual(self.backend.companies[0]["corpo"], "Pão.\n")
        self.fake("cat")
        for ask in (lambda: self.backend.askAI("quebrar", task, "Logo", "y", ""),
                    lambda: self.backend.analyze(project, ""),
                    lambda: self.backend.assistant.askChat(project, [{"quem": "Você", "texto": "oi"}], "e aí?")):
            _, _, ok, text = self.wait(ask)
            self.assertTrue(ok)
            self.assertIn("Tom informal.", text)
            self.assertIn("Pão.", text)
            self.backend.aiFinished.disconnect()

    def test_overviews(self) -> None:
        assistant = self.backend.assistant
        self.assertEqual(assistant.askOverview("triagem", ""), 0)
        self.assertEqual(assistant.askOverview("outro", ""), 0)
        company = self.backend.saveCompany("", "Acme", "ideia", "Pão.\n", "")
        self.backend.createIdea("Entrega em casa", "de manhã")
        self.fake("cat")
        _, _, _, text = self.wait(lambda: assistant.askOverview("triagem", ""))
        self.assertIn("Entrega em casa", text)
        self.backend.aiFinished.disconnect()
        _, _, _, text = self.wait(lambda: assistant.askOverview("prioridades", ""))
        self.assertIn("Acme", text)
        self.assertTrue(company)

    def test_dump_is_read_and_created(self) -> None:
        assistant = self.backend.assistant
        company = self.backend.saveCompany("", "Acme", "ideia", "x\n", "")
        project = self.backend.saveProject("", "Site", company, "em-andamento", "x\n", "", "")
        items = assistant.parseDump(
            'Aqui: [{"tipo":"tarefa","titulo":"Comprar domínio","destino":"Acme › Site"},'
            '{"tipo":"decisão","titulo":"Qual cor?","destino":"Acme"},'
            '{"tipo":"documento","titulo":"Ata","texto":"nota","destino":"Acme › Site"},'
            '{"tipo":"??","titulo":"Vender bolo","destino":"nada"},{"titulo":""}]')
        self.assertEqual([i["tipo"] for i in items], ["tarefa", "decisao", "documento", "ideia"])
        self.assertEqual([i["destino"] for i in items], [project, company, project, ""])
        for item in items:
            self.assertTrue(assistant.createItem(item["tipo"], item["titulo"], item["texto"], item["destino"]))
        self.assertEqual(len(self.backend.tasks), 1)
        self.assertEqual(len(self.backend.ideas), 1)
        self.assertEqual(len(self.backend.entries), 2)
        self.assertFalse(assistant.createItem("tarefa", "sem projeto", "", company))
        self.assertFalse(assistant.createItem("decisao", "sem destino", "", ""))
        self.assertEqual(assistant.parseDump("não sei"), [])

    def test_analysis_is_kept_as_document(self) -> None:
        company = self.backend.saveCompany("", "Acme", "ideia", "x\n", "")
        self.assertTrue(self.backend.assistant.saveAnalysis(company, "texto\n---DIAGNOSTICO---\nparado"))
        document = self.backend.entries[0]
        self.assertIn("Análise de Acme", document["titulo"])
        self.assertIn("# Diagnostico", document["corpo"])

    def test_board_proposal_is_applied_only_when_marked(self) -> None:
        assistant = self.backend.assistant
        company = self.backend.saveCompany("", "Acme", "ideia", "x\n", "")
        project = self.backend.saveProject("", "Site", company, "em-andamento", "x\n", "", "")
        logo = self.backend.saveTask("", "Logo", project, "a-fazer", "corpo logo", "", [])
        price = self.backend.saveTask("", "Preço", project, "a-fazer", "y", "", [])
        self.fake("cat")
        _, _, ok, text = self.wait(lambda: assistant.askBoard("atualizar", project, "terminei o logo"))
        self.assertIn("T1 | ", text)
        self.assertIn("terminei o logo", text)
        self.backend.aiFinished.disconnect()
        self.assertEqual(assistant.askBoard("atualizar", project, " "), 0)
        codes = {task["titulo"]: code for code, task in assistant._board.items()}
        answer = json.dumps({"observacoes": "ok", "mudancas": [
            {"tarefa": codes["Logo"], "estado": "concluida"},
            {"tarefa": codes["Preço"], "prioridade": "alta", "prazo": "2026-01-31", "depende": ["N1"]},
            {"tarefa": "N1", "titulo": "Falar com fornecedor"},
            {"tarefa": "N2", "titulo": "Não marcada"},
            {"tarefa": "T99", "estado": "concluida"},
            {"tarefa": codes["Logo"], "estado": "a-fazer"}]})
        parsed = assistant.parseBoard(answer)
        self.assertEqual([c["codigo"] for c in parsed["mudancas"]],
                         [codes["Logo"], codes["Preço"], "N1", "N2"])
        parsed["mudancas"][3]["marcado"] = False
        self.assertEqual(assistant.applyBoard(project, parsed["mudancas"]), {"feitas": 3, "falhas": []})
        tasks = {t["titulo"]: t for t in self.backend.tasks}
        self.assertEqual(sorted(tasks), ["Falar com fornecedor", "Logo", "Preço"])
        self.assertEqual(tasks["Logo"]["estado"], "concluida")
        self.assertEqual(tasks["Logo"]["corpo"], "corpo logo\n")
        self.assertEqual((tasks["Preço"]["prioridade"], tasks["Preço"]["prazo"]), ("alta", "2026-01-31"))
        self.assertEqual(tasks["Preço"]["bloqueada_por"], [tasks["Falar com fornecedor"]["id"]])
        self.assertTrue(logo and price)
        self.assertFalse(assistant.parseBoard("não sei")["ok"])

    def test_board_does_not_overwrite_task_changed_meanwhile(self) -> None:
        assistant = self.backend.assistant
        company = self.backend.saveCompany("", "Acme", "ideia", "x\n", "")
        project = self.backend.saveProject("", "Site", company, "em-andamento", "x\n", "", "")
        task = self.backend.saveTask("", "Logo", project, "a-fazer", "antes", "", [])
        self.fake("cat")
        self.wait(lambda: assistant.askBoard("revisar", project, ""))
        changes = assistant.parseBoard('{"mudancas":[{"tarefa":"T1","estado":"concluida"}]}')["mudancas"]
        digest = self.backend.tasks[0]["hash"]
        self.assertTrue(assistant.appendToTask(task, "## Pronto quando", digest))
        self.assertEqual(assistant.applyBoard(project, changes), {"feitas": 0, "falhas": ["Logo"]})
        self.assertEqual(self.backend.tasks[0]["estado"], "a-fazer")
        self.assertIn("## Pronto quando", self.backend.tasks[0]["corpo"])

    def test_project_summaries_and_task_actions(self) -> None:
        assistant = self.backend.assistant
        company = self.backend.saveCompany("", "Acme", "ideia", "x\n", "")
        project = self.backend.saveProject("", "Site", company, "em-andamento", "Vender.\n", "", "")
        task = self.backend.saveTask("", "Logo", project, "a-fazer", "y", "", [])
        self.fake("cat")
        for ask in (lambda: assistant.askProject("semana", project, ""),
                    lambda: self.backend.askAI("pronto", task, "Logo", "y", "")):
            _, _, ok, text = self.wait(ask)
            self.assertTrue(ok)
            self.assertIn("Vender.", text) if "semana" in text else self.assertIn("Pronto quando", text)
            self.backend.aiFinished.disconnect()
        self.assertEqual(assistant.askProject("semana", "nada", ""), 0)

    def test_failure_is_reported(self) -> None:
        self.fake("exit 1")
        _, _, ok, text = self.wait(lambda: self.backend.askAI("criticar", "", "Ideia", "texto", ""))
        self.assertFalse(ok)
        self.assertIn("Claude", text)

    def test_missing_program_and_timeout(self) -> None:
        self.backend._ai.executable = str(Path(self.temp.name) / "nada")
        _, _, ok, text = self.wait(lambda: self.backend.askAI("criticar", "", "Ideia", "texto", ""))
        self.assertFalse(ok)
        self.assertIn("Não encontrei", text)
        self.fake("exec sleep 5")
        self.backend._ai.timeout_ms = 200
        _, _, ok, text = self.wait(lambda: self.backend.askAI("criticar", "", "Ideia", "texto", ""))
        self.assertFalse(ok)
        self.assertIn("demorou", text)

    def test_nothing_to_send(self) -> None:
        self.assertEqual(self.backend.askAI("criticar", "", "", "  ", ""), 0)
        self.assertEqual(self.backend.askAI("outro", "", "a", "b", ""), 0)

    def test_reading_the_answer(self) -> None:
        self.assertEqual(
            self.backend.suggestedTasks("Aqui:\n- **Definir** preço.\n2. Falar com clientes\n- [ ] Definir preço\n"),
            ["Definir preço", "Falar com clientes"])
        self.assertEqual(
            self.backend.splitAnswer("```markdown\n## O que é\n\nPão\n```\n---PERGUNTAS---\n1. Onde?"),
            ["## O que é\n\nPão", "1. Onde?"])


if __name__ == "__main__":
    unittest.main()
