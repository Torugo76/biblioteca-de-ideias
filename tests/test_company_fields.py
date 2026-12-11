import tempfile
import unittest
from pathlib import Path

from PySide6.QtCore import QCoreApplication

from biblioteca_ideias.backend import Backend


class CompanyFieldsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.application = QCoreApplication.instance() or QCoreApplication([])

    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory()
        self.backend = Backend(Path(self.temporary.name) / "cofre")
        body = "## O que é\n\nTexto próprio.\n"
        self.company_id = self.backend.saveCompany("", "Acme", "ideia", body, "")

    def tearDown(self) -> None:
        self.backend.close()
        self.backend._lock.unlock()
        self.temporary.cleanup()

    def company(self) -> dict:
        return self.backend.companies[0]

    def test_state_and_color_keep_title_body_and_each_other(self) -> None:
        body = self.company()["corpo"]
        color = self.backend.companyColors[0]
        state = self.backend.companyStates[1]["chave"]

        self.assertTrue(self.backend.setCompanyColor(self.company_id, color, self.company()["hash"]))
        self.assertTrue(self.backend.setCompanyState(self.company_id, state, self.company()["hash"]))

        saved = self.company()
        self.assertEqual((saved["titulo"], saved["corpo"]), ("Acme", body))
        self.assertEqual((saved["cor"], saved["estado"]), (color, state))
        self.assertTrue(self.backend.noticeTransient)

        self.assertTrue(self.backend.setCompanyColor(self.company_id, "", saved["hash"]))
        self.assertEqual(self.company()["cor"], "")

    def test_invalid_values_and_stale_hash_are_refused(self) -> None:
        current = self.company()["hash"]

        self.assertFalse(self.backend.setCompanyColor(self.company_id, "#000000", current))
        self.assertFalse(self.backend.setCompanyState(self.company_id, "inexistente", current))
        self.assertFalse(self.backend.setCompanyColor(
            self.company_id, self.backend.companyColors[0], "hash-antigo"))

        self.assertEqual(self.company()["hash"], current)
        self.assertFalse(self.backend.noticeTransient)


if __name__ == "__main__":
    unittest.main()
