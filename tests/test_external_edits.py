import tempfile
import unittest
from pathlib import Path

from biblioteca_ideias.bootstrap import BootstrapError, validate_existing_vault
from biblioteca_ideias.git_sync import STATE_SYNCED
from biblioteca_ideias.storage import COLUMNS, CollisionError, MarkdownStore

import test_git_sync as base
from test_git_sync import git


class ExternalEditTest(unittest.TestCase):
    """Edições feitas direto na pasta não podem travar o aplicativo."""

    configure = staticmethod(base.GitIntegrationTest.configure)
    coordinator = base.GitIntegrationTest.coordinator
    tearDown = base.GitIntegrationTest.tearDown

    def setUp(self) -> None:
        base.GitIntegrationTest.setUp(self)
        self.store = MarkdownStore(self.a, state_dir=self.root / "state")
        self.idea = self.store.create("Minha Ideia", "original")
        git(self.a, "add", "-A")
        git(self.a, "commit", "-m", "cartão")
        git(self.a, "push", "origin", "main")

    def sync(self) -> None:
        coordinator = self.coordinator(self.a)
        try:
            coordinator.request_sync()
            self.assertTrue(coordinator.wait_for_idle())
            self.assertEqual(coordinator.state, STATE_SYNCED)
        finally:
            coordinator.close()
        self.assertEqual(git(self.a, "rev-parse", "HEAD"), git(self.a, "rev-parse", "origin/main"))

    def tracked(self) -> str:
        return git(self.a, "ls-files", "--", "entrada")

    def test_edit_and_rename_are_committed_with_title_name(self) -> None:
        renamed = self.idea.path.with_name("minha-ideia.md")
        self.idea.path.rename(renamed)
        renamed.write_text(renamed.read_text(encoding="utf-8") + "fora do app\n", encoding="utf-8")
        self.sync()
        self.assertFalse(renamed.exists())
        self.assertIn("fora do app", self.idea.path.read_text(encoding="utf-8"))
        self.assertEqual(git(self.a, "status", "--porcelain"), "")

    def test_invalid_and_loose_files_do_not_block(self) -> None:
        draft = self.a / "entrada" / "rascunho.md"
        draft.write_text("sem cabeçalho\n", encoding="utf-8")
        (self.a / "entrada" / ".nota.swp").write_text("x", encoding="utf-8")
        self.idea.path.write_text(
            self.idea.path.read_text(encoding="utf-8") + "mudou\n", encoding="utf-8"
        )
        self.sync()
        self.assertEqual(draft.read_text(encoding="utf-8"), "sem cabeçalho\n")
        self.assertNotIn("rascunho", self.tracked())
        self.assertEqual(git(self.a, "diff", "--name-only"), "")
        self.assertEqual([idea.title for idea in self.store.list_ideas()], ["Minha Ideia"])
        self.assertEqual(len(self.store.problems), 1)

    def test_broken_card_is_not_published_as_deletion(self) -> None:
        self.idea.path.rename(self.idea.path.with_name("novo.md"))
        self.idea.path.with_name("novo.md").write_text("quebrado\n", encoding="utf-8")
        head = git(self.a, "rev-parse", "HEAD")
        coordinator = self.coordinator(self.a)
        try:
            coordinator.request_sync()
            self.assertTrue(coordinator.wait_for_idle())
        finally:
            coordinator.close()
        self.assertEqual(git(self.a, "rev-parse", "HEAD"), head)

    def test_create_never_overwrites_invalid_file(self) -> None:
        draft = self.a / "entrada" / "Rascunho.md"
        draft.write_text("sem cabeçalho\n", encoding="utf-8")
        with self.assertRaises(CollisionError):
            self.store.create("Rascunho", "x")
        self.assertEqual(draft.read_text(encoding="utf-8"), "sem cabeçalho\n")

    def test_app_opens_vault_with_pending_edits(self) -> None:
        git(self.a, "remote", "set-url", "origin",
            "https://github.com/Torugo76/biblioteca-de-ideias-cofre.git")
        for column, _title in COLUMNS:
            (self.a / column).mkdir(exist_ok=True)
        self.idea.path.rename(self.idea.path.with_name("minha-ideia.md"))
        with self.assertRaises(BootstrapError):
            validate_existing_vault(self.a)
        validate_existing_vault(self.a, allow_local_changes=True)


if __name__ == "__main__":
    unittest.main()
