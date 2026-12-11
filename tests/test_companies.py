import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from PySide6.QtCore import QCoreApplication

from biblioteca_ideias.backend import Backend
from biblioteca_ideias.storage import FORMAT_FILE

QML = Path(__file__).parents[1] / "src" / "biblioteca_ideias" / "qml" / "Main.qml"


class CompaniesTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.app = QCoreApplication.instance() or QCoreApplication([])

    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.vault = Path(self.temp.name) / "cofre"
        self.backend = Backend(vault=self.vault)

    def tearDown(self) -> None:
        self.backend.close()
        self.temp.cleanup()

    def company(self, name: str = "Acme", company_id: str = "", state: str = "ideia",
                digest: str = "") -> str:
        return self.backend.saveCompany(company_id, name, state, "## O que é\n\ntexto\n", digest)

    def test_checklist_on_reading_page_can_be_clicked(self) -> None:
        body = "# Acme\n\n- [ ] um\n\n```\n- [ ] exemplo\n```\n- [x] dois\n"
        company_id = self.backend.saveCompany("", "Acme", "ideia", body, "")
        record = self.backend.companies[0]
        shown = self.backend.pageMarkdown("Acme", record["corpo"])
        self.assertIn("- [☐](marcar:0) um", shown)
        self.assertIn("- [☑](marcar:1) dois", shown)
        self.assertIn("- [ ] exemplo", shown)

        self.assertTrue(self.backend.toggleCheck(company_id, 1, record["hash"]))
        saved = self.backend.companies[0]
        self.assertIn("- [ ] dois", saved["corpo"])
        self.assertIn("- [ ] exemplo", saved["corpo"])
        # Hash antigo ou índice inexistente não gravam nada.
        self.assertFalse(self.backend.toggleCheck(company_id, 0, record["hash"]))
        self.assertFalse(self.backend.toggleCheck(company_id, 9, saved["hash"]))
        self.assertEqual(self.backend.companies[0]["corpo"], saved["corpo"])

        self.backend.createIdea("Ideia", "- [ ] item", "", "entrada")
        idea = self.backend.ideas[0]
        self.assertTrue(self.backend.toggleCheck(idea["id"], 0, idea["hash"]))
        self.assertIn("- [x] item", self.backend.ideas[0]["corpo"])

    def test_create_and_rename_keeps_identity_and_extra_fields(self) -> None:
        company_id = self.company()
        self.assertTrue(company_id)
        path = self.vault / "empresas" / "Acme.md"
        path.write_text(path.read_text().replace("titulo:", "site: x\ntitulo:"), encoding="utf-8")
        self.backend.reload()
        item = self.backend.companies[0]
        self.assertEqual(self.company("Acme Novo", company_id, "operacao", item["hash"]), company_id)
        self.assertFalse(path.exists())
        text = (self.vault / "empresas" / "Acme Novo.md").read_text(encoding="utf-8")
        self.assertIn("site: x", text)
        self.assertIn("estado: operacao", text)
        self.assertEqual((self.vault / FORMAT_FILE).read_text(), "2\n")

    def test_duplicate_name_and_stale_edit_are_refused(self) -> None:
        company_id = self.company()
        self.assertEqual(self.company("ACME"), "")
        self.assertEqual(self.company("Acme", company_id, digest="velho"), "")
        self.assertEqual(len(self.backend.companies), 1)

    def test_failed_save_does_not_mark_the_format(self) -> None:
        self.assertEqual(self.company("   "), "")
        self.assertFalse((self.vault / FORMAT_FILE).exists())

    def test_link_keep_and_remove_company_on_idea(self) -> None:
        company_id = self.company()
        self.assertTrue(self.backend.createIdea("Ideia", "texto", company_id))
        idea = self.backend.ideas[0]
        self.assertEqual(idea["empresa"], company_id)
        self.assertTrue(self.backend.saveIdea(
            idea["id"], "Ideia", "novo", "avaliando", idea["hash"]))
        idea = self.backend.ideas[0]
        self.assertEqual(idea["empresa"], company_id)
        self.assertTrue(self.backend.saveIdea(
            idea["id"], "Ideia", "novo", "avaliando", idea["hash"], ""))
        self.assertEqual(self.backend.ideas[0]["empresa"], "")

    def project(self, company_id: str, name: str = "Site", source: str = "",
                project_id: str = "", digest: str = "") -> str:
        return self.backend.saveProject(
            project_id, name, company_id, "planejamento", "texto\n", digest, source)

    def test_promote_keeps_idea_untouched_and_only_once(self) -> None:
        company_id = self.company()
        self.assertTrue(self.backend.createIdea("Ideia", "texto"))
        idea = self.backend.ideas[0]
        project_id = self.project(company_id, "Ideia", idea["id"])
        self.assertTrue(project_id)
        self.assertEqual(self.backend.ideas[0]["hash"], idea["hash"])
        self.assertEqual(self.backend.projects[0]["ideia_origem"], idea["id"])
        self.assertEqual(self.project(company_id, "Outro", idea["id"]), "")
        item = self.backend.projects[0]
        self.assertTrue(self.project(company_id, "Renomeado", project_id=project_id,
                                     digest=item["hash"]))
        self.assertEqual(self.backend.projects[0]["ideia_origem"], idea["id"])

    def test_project_names_are_unique_per_company_only(self) -> None:
        first, second = self.company("Acme"), self.company("Beta")
        self.assertTrue(self.project(first))
        self.assertTrue(self.project(second))
        self.assertEqual(self.project(first, "SITE"), "")
        self.assertEqual(self.project("inexistente"), "")
        self.assertEqual(len(self.backend.projects), 2)

    def task(self, project_id: str, name: str = "Logo", blockers: list | None = None,
             task_id: str = "", digest: str = "") -> str:
        return self.backend.saveTask(
            task_id, name, project_id, "a-fazer", "texto\n", digest, blockers or [])

    def by_id(self, task_id: str) -> dict:
        return next(item for item in self.backend.tasks if item["id"] == task_id)

    def test_task_moves_keep_dependencies_and_text(self) -> None:
        project = self.project(self.company())
        first = self.task(project)
        second = self.task(project, "Logo", [first])
        self.assertNotEqual(first, second)
        self.assertTrue(self.backend.moveTask(second, "em-revisao", self.by_id(second)["hash"]))
        item = self.by_id(second)
        self.assertEqual((item["estado"], item["bloqueada_por"], item["corpo"]),
                         ("em-revisao", [first], "texto\n"))
        self.assertFalse(self.backend.moveTask(second, "concluida", "velho"))
        self.assertFalse(self.backend.moveTask(second, "inventado", item["hash"]))

    def test_dependency_cycle_and_missing_project_are_refused(self) -> None:
        project = self.project(self.company())
        first = self.task(project, "A")
        second = self.task(project, "B", [first])
        third = self.task(project, "C", [second])
        self.assertEqual(self.task(project, "A", [third], first, self.by_id(first)["hash"]), "")
        self.assertEqual(self.task("inexistente"), "")
        self.assertEqual(len(self.backend.tasks), 3)

    def entry(self, folder: str, company: str = "", project: str = "", value: str = "",
              name: str = "Registro", entry_id: str = "", digest: str = "") -> str:
        return self.backend.saveEntry(
            folder, entry_id, name, company, project, "texto\n", digest, value)

    def test_directorates_decisions_and_documents(self) -> None:
        company = self.company()
        project = self.project(company)
        directorate = self.entry("diretorias", company, value="Ana")
        self.assertTrue(directorate)
        decision = self.entry("decisoes", company, project, "pendente")
        self.assertTrue(decision)
        self.assertTrue(self.entry("documentos", company))
        self.assertTrue(self.entry("documentos", company))  # nomes podem repetir
        item = next(e for e in self.backend.entries if e["id"] == decision)
        self.assertEqual((item["projeto"], item["empresa"]), (project, ""))
        self.assertEqual(self.entry("decisoes", company, value="talvez"), "")
        self.assertEqual(self.entry("documentos", "inexistente"), "")
        self.assertEqual(self.entry("empresas", company), "")

    def test_task_keeps_directorate_when_moved(self) -> None:
        company = self.company()
        project = self.project(company)
        directorate = self.entry("diretorias", company)
        task = self.backend.saveTask(
            "", "Logo", project, "a-fazer", "x\n", "", [], directorate)
        self.assertTrue(self.backend.moveTask(task, "concluida", self.by_id(task)["hash"]))
        self.assertEqual(self.by_id(task)["diretoria"], directorate)
        self.assertEqual(self.backend.saveTask(
            "", "Outra", project, "a-fazer", "x\n", "", [], "inexistente"), "")

    def record(self, record_id: str) -> dict:
        everything = (self.backend.ideas + self.backend.companies + self.backend.projects
                      + self.backend.tasks + self.backend.entries)
        return next(item for item in everything if item["id"] == record_id)

    def delete(self, record_id: str) -> bool:
        return self.backend.deleteRecord(record_id, self.record(record_id)["hash"])

    def test_company_and_project_are_only_deleted_when_empty(self) -> None:
        company = self.company()
        project = self.project(company)
        task = self.task(project)
        decision = self.entry("decisoes", "", project, "pendente")
        self.assertTrue(self.backend.createIdea("Ideia", "texto", company))
        idea = self.backend.ideas[0]["id"]
        self.assertFalse(self.delete(company))
        self.assertFalse(self.delete(project))
        self.assertTrue(self.delete(task))
        self.assertTrue(self.delete(decision))
        self.assertTrue(self.delete(project))
        self.assertFalse(self.delete(company))  # ainda há uma ideia ligada
        self.assertTrue(self.delete(idea))
        self.assertTrue(self.delete(company))
        self.assertEqual(self.backend.companies, [])
        self.assertEqual(list(self.vault.rglob("*.md")), [])

    def test_stale_delete_is_refused(self) -> None:
        company = self.company()
        self.assertFalse(self.backend.deleteRecord(company, "velho"))
        self.assertFalse(self.backend.deleteRecord("inexistente", ""))
        self.assertEqual(len(self.backend.companies), 1)

    def test_deleted_items_can_be_restored(self) -> None:
        company = self.company()
        project = self.project(company)
        task = self.task(project)
        original = (self.vault / "tarefas").glob("*.md").__next__().read_bytes()
        self.assertTrue(self.delete(task))
        self.assertTrue(self.delete(project))
        self.assertEqual([item["tipo"] for item in self.backend.deleted].count("Tarefa"), 1)
        self.assertFalse(self.backend.restoreRecord(task))  # o projeto ainda está excluído
        self.assertTrue(self.backend.restoreRecord(project))
        self.assertTrue(self.backend.restoreRecord(task))
        self.assertEqual((self.vault / "tarefas").glob("*.md").__next__().read_bytes(), original)
        self.assertEqual(self.backend.deleted, [])
        self.assertFalse(self.backend.restoreRecord(task))

    def test_restore_never_overwrites_a_newer_idea(self) -> None:
        self.assertTrue(self.backend.createIdea("Nome", "antiga"))
        old = self.backend.ideas[0]["id"]
        self.assertTrue(self.delete(old))
        self.assertTrue(self.backend.createIdea("Nome", "nova"))
        self.assertFalse(self.backend.restoreRecord(old))
        self.assertIn("nova", self.backend.ideas[0]["corpo"])
        self.assertEqual(len(self.backend.deleted), 1)

    def test_idea_becomes_company_and_links_to_existing_one(self) -> None:
        self.assertTrue(self.backend.createIdea("Ideia", "texto"))
        idea = self.backend.ideas[0]
        company = self.backend.saveCompany("", "Mimo", "ideia", "x", "", idea["id"])
        self.assertTrue(company)
        self.assertEqual(self.backend.companies[0]["ideia_origem"], idea["id"])
        self.assertEqual(self.backend.ideas[0]["hash"], idea["hash"])
        self.assertEqual(self.backend.saveCompany("", "Outra", "ideia", "x", "", idea["id"]), "")
        # A mesma ideia ainda pode originar um projeto.
        self.assertTrue(self.project(company, "App", idea["id"]))
        other = self.company("Beta")
        item = self.record(other)
        self.assertFalse(self.backend.linkOrigin(other, idea["id"], item["hash"]))
        self.assertTrue(self.backend.createIdea("Segunda", "texto"))
        second = next(i for i in self.backend.ideas if i["titulo"] == "Segunda")
        self.assertTrue(self.backend.linkOrigin(other, second["id"], item["hash"]))
        self.assertEqual(self.record(other)["corpo"], item["corpo"])
        self.assertFalse(self.backend.linkOrigin(
            other, second["id"], self.record(other)["hash"]))

    def test_page_preview_omits_only_a_repeated_title(self) -> None:
        shown = self.backend.pageMarkdown("app - (Mimo)", "# App (Mimo)\n\ncorpo")
        self.assertEqual(shown.strip(), "corpo")
        self.assertIn("# Outro", self.backend.pageMarkdown("app", "# Outro\n\ncorpo"))

    def test_search_ignores_accents_and_ranks_titles_first(self) -> None:
        company = self.company("Padaria Pão")
        self.project(company, "Site")
        self.assertTrue(self.backend.createIdea("Outra", "falar com a padaria sobre pao"))
        found = self.backend.search("PAO padaria")
        self.assertEqual([item["tipo"] for item in found], ["Empresa", "Ideia"])
        self.assertEqual(self.backend.search("   "), [])
        self.assertEqual(self.backend.search("inexistente"), [])

    def test_checklist_progress_ignores_blank_items(self) -> None:
        self.assertTrue(self.backend.createIdea("A", "- [x] um\n- [ ] dois\n- [ ]\n"))
        self.assertEqual(self.backend.ideas[0]["progresso"], "1/2")

    def test_screen_loads_without_qml_errors(self) -> None:
        # Em outro processo: a tela exige QGuiApplication, e os demais testes já
        # podem ter criado um QCoreApplication neste.
        self.task(self.project(self.company()))
        self.backend.close()
        self.backend._lock.unlock()
        script = (
            "import sys\n"
            "from PySide6.QtCore import QUrl\n"
            "from PySide6.QtGui import QGuiApplication\n"
            "from PySide6.QtQml import QQmlApplicationEngine\n"
            "from biblioteca_ideias.backend import Backend\n"
            "app = QGuiApplication(sys.argv)\n"
            "backend = Backend(vault=__import__('pathlib').Path(sys.argv[1]))\n"
            "engine = QQmlApplicationEngine()\n"
            "found = []\n"
            "engine.warnings.connect(lambda items: found.extend(i.toString() for i in items))\n"
            "engine.rootContext().setContextProperty('backend', backend)\n"
            "engine.load(QUrl.fromLocalFile(sys.argv[2]))\n"
            "app.processEvents()\n"
            "errors = [w for w in found if 'Error' in w]\n"
            "ok = bool(engine.rootObjects()) and not errors\n"
            "print('\\n'.join(found))\n"
            "del engine\n"
            "backend.close()\n"
            "sys.exit(0 if ok else 1)\n"
        )
        result = subprocess.run(
            [sys.executable, "-c", script, str(self.vault), str(QML)],
            capture_output=True, text=True, timeout=60,
            env={**os.environ, "QT_QPA_PLATFORM": "offscreen",
                 "PYTHONPATH": str(QML.parents[2])},
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
