from __future__ import annotations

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
