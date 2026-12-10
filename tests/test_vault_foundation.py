import unittest
import uuid

import test_conflicts as conflicts
import test_external_edits as external
from test_conflicts import git

from biblioteca_ideias.storage import (
    FORMAT_FILE, MarkdownStore, StorageError, record_filename,
)

NOW = "2026-01-01T10:00:00-03:00"


def write_record(repo, folder, title, body="texto\n", record_id=None, **extra):
    record_id = record_id or str(uuid.uuid4())
    path = repo / folder / record_filename(folder, title, record_id)
    path.parent.mkdir(exist_ok=True)
    path.write_bytes(MarkdownStore._serialize(record_id, title, body, NOW, NOW, extra))
    return path, record_id


class ExtraFieldsTest(external.ExternalEditTest):
    """Reaproveita o cofre sincronizado dos testes de edição externa."""

    def add_field(self) -> None:
        text = self.idea.path.read_text(encoding="utf-8")
        self.idea.path.write_text(text.replace("titulo:", "empresa: acme\ntitulo:"), encoding="utf-8")

    def test_unknown_field_survives_save(self) -> None:
        self.add_field()
        idea = self.store.list_ideas()[0]
        saved = self.store.save_idea(
            idea.idea_id, "Outro título", "novo", "avaliando", idea.content_hash
        )
        self.assertIn("empresa: acme", saved.path.read_text(encoding="utf-8"))

    def test_current_vault_is_not_changed_by_opening_or_syncing(self) -> None:
        head = git(self.a, "rev-parse", "HEAD")
        MarkdownStore(self.a, state_dir=self.root / "state").list_ideas()
        self.sync()
        self.assertEqual(git(self.a, "rev-parse", "HEAD"), head)
        self.assertFalse((self.a / FORMAT_FILE).exists())

    def test_new_types_are_synced_and_mark_the_format(self) -> None:
        company, _ = write_record(self.a, "empresas", "Acme", estado="ideia")
        first, _ = write_record(self.a, "tarefas", "Definir logo")
        second, _ = write_record(self.a, "tarefas", "Definir logo")
        self.assertNotEqual(first.name, second.name)
        self.sync()
        tracked = git(self.a, "ls-files")
        for path in (company, first, second):
            self.assertIn(path.relative_to(self.a).as_posix(), tracked)
        self.assertEqual((self.a / FORMAT_FILE).read_text(), "2\n")
        self.assertEqual(git(self.a, "status", "--porcelain"), "")
        self.assertEqual(len(self.store.list_ideas()), 1)

    def test_newer_format_is_refused_without_changes(self) -> None:
        (self.a / FORMAT_FILE).write_text("99\n", encoding="ascii")
        with self.assertRaises(StorageError):
            MarkdownStore(self.a, state_dir=self.root / "state")
        with self.assertRaises(StorageError):
            self.store.list_ideas()


class FoundationConflictTest(conflicts.ConflictResolutionTest):
    def resolve(self, action: str, **kwargs) -> None:
        local, remote = (git(self.local, "rev-parse", ref) for ref in ("HEAD", "origin/main"))
        conflict_id = self.manager.prepare(local, remote)
        for item in self.manager.list_pending():
            self.manager.choose(conflict_id, item["id"], action, **kwargs)
        self.assertEqual(git(self.local, "rev-parse", "HEAD"), git(self.bare, "rev-parse", "main"))
        self.assertEqual(git(self.local, "status", "--porcelain"), "")

    def diverge_company(self) -> str:
        record_id = str(uuid.uuid4())
        for repo, body in ((self.local, "local\n"), (self.other, "remoto\n")):
            write_record(repo, "empresas", "Acme", body, record_id, estado="ideia")
            if repo == self.other:  # só um lado já tem a versão de formato
                (repo / FORMAT_FILE).write_text("2\n", encoding="ascii")
            git(repo, "add", "-A")
            git(repo, "commit", "-m", body.strip())
        git(self.other, "push", str(self.bare), "main")
        self.service.fetch()
        return record_id

    def test_new_type_reconciles_every_action(self) -> None:
        for index, action in enumerate(("local", "remote", "both", "combined")):
            with self.subTest(action=action):
                if index:
                    self.tearDown()
                    self.setUp()
                self.diverge_company()
                kwargs = ({"title": "Acme", "body": "junto\n", "status": "entrada"}
                          if action == "combined" else {})
                self.resolve(action, **kwargs)
                files = sorted((self.local / "empresas").glob("*.md"))
                self.assertEqual(len(files), 2 if action == "both" else 1)
                for path in files:
                    self.assertIn("estado: ideia", path.read_text(encoding="utf-8"))
                self.assertEqual((self.local / FORMAT_FILE).read_text(), "2\n")
                self.assertEqual(
                    len(list((self.local / "entrada").glob("*.md"))), 1,
                )

    def test_unknown_field_survives_idea_conflict(self) -> None:
        for repo, body in ((self.local, "local\n"), (self.other, "remoto\n")):
            path = next((repo / "entrada").glob("*.md"))
            text = path.read_text(encoding="utf-8").replace("base\n", body)
            path.write_text(text.replace("titulo:", "empresa: acme\ntitulo:"), encoding="utf-8")
            git(repo, "add", "-A")
            git(repo, "commit", "-m", body.strip())
        git(self.other, "push", str(self.bare), "main")
        self.service.fetch()
        self.resolve("both")
        files = list((self.local / "entrada").glob("*.md"))
        self.assertEqual(len(files), 2)
        for path in files:
            self.assertIn("empresa: acme", path.read_text(encoding="utf-8"))


def load_tests(loader, _tests, _pattern):
    """Roda só os testes daqui, sem repetir os herdados."""
    suite = unittest.TestSuite()
    for case in (ExtraFieldsTest, FoundationConflictTest):
        suite.addTests(case(name) for name in vars(case) if name.startswith("test_"))
    return suite
