import unittest

import test_external_edits as external
from test_conflicts import git

from biblioteca_ideias.git_sync import STATE_SYNCED


class DeleteSyncTest(external.ExternalEditTest):
    def test_deletion_reaches_the_remote(self) -> None:
        idea = self.store.list_ideas()[0]
        path = self.store.delete(idea.idea_id, idea.content_hash)
        coordinator = self.coordinator(self.a)
        try:
            coordinator.request_save((path,), "excluir")
            self.assertTrue(coordinator.wait_for_idle())
            self.assertEqual(coordinator.state, STATE_SYNCED)
        finally:
            coordinator.close()
        remaining = git(self.a, "ls-tree", "-r", "--name-only", "origin/main", "--", "entrada")
        self.assertEqual(remaining, "entrada/.gitkeep")
        self.assertEqual(git(self.a, "status", "--porcelain"), "")


def load_tests(loader, _tests, _pattern):
    return unittest.TestSuite([DeleteSyncTest("test_deletion_reaches_the_remote")])
