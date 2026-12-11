import tempfile
import unittest
from pathlib import Path

from PySide6.QtCore import QCoreApplication

from biblioteca_ideias.backend import Backend


class TaskFieldsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.application = QCoreApplication.instance() or QCoreApplication([])

    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory()
        self.backend = Backend(Path(self.temporary.name) / "cofre")
        company = self.backend.saveCompany("", "Acme", "ideia", "texto", "")
        self.project = self.backend.saveProject(
            "", "Site", company, "planejamento", "texto", "", "")

    def tearDown(self) -> None:
        self.backend.close()
        self.backend._lock.unlock()
        self.temporary.cleanup()

    def save(self, deadline=None, priority=None) -> str:
        current = self.backend.tasks[0] if self.backend.tasks else None
        return self.backend.saveTask(
            current["id"] if current else "", "Tarefa", self.project, "a-fazer", "texto",
            current["hash"] if current else "", [], None, deadline, priority)

    def file_text(self) -> str:
        return next((Path(self.temporary.name) / "cofre" / "tarefas").glob("*.md")).read_text()

    def test_empty_values_do_not_add_fields(self) -> None:
        self.assertTrue(self.save("", ""))
        self.assertNotIn("prazo", self.file_text())
        self.assertNotIn("prioridade", self.file_text())

    def test_saved_values_survive_moves_and_can_be_cleared(self) -> None:
        self.assertTrue(self.save("2026-12-20", "alta"))
        task = self.backend.tasks[0]
        self.assertTrue(self.backend.moveTask(task["id"], "em-andamento", task["hash"]))
        moved = self.backend.tasks[0]
        self.assertEqual((moved["prazo"], moved["prioridade"]), ("2026-12-20", "alta"))
        self.assertTrue(self.save("", ""))
        self.assertEqual((self.backend.tasks[0]["prazo"], self.backend.tasks[0]["prioridade"]), ("", ""))

    def test_invalid_values_are_refused(self) -> None:
        self.assertTrue(self.save())
        before = self.backend.tasks[0]["hash"]
        for deadline, priority in (("2026-02-30", None), ("20/12/2026", None),
                                   ("20261220", None), (None, "urgente")):
            self.assertEqual(self.save(deadline, priority), "", (deadline, priority))
        self.assertEqual(self.backend.tasks[0]["hash"], before)

    def test_impossible_date_written_by_hand_does_not_stop_the_app(self) -> None:
        self.assertTrue(self.save())
        path = next((Path(self.temporary.name) / "cofre" / "tarefas").glob("*.md"))
        broken = path.read_text().replace("estado: a-fazer", "estado: a-fazer\nprazo: 2026-02-30")
        path.write_text(broken)

        self.backend.reload()

        self.assertEqual(self.backend.tasks, [])
        self.assertEqual(path.read_text(), broken)


if __name__ == "__main__":
    unittest.main()
