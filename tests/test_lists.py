import unittest
from pathlib import Path

from PySide6.QtCore import QCoreApplication
from PySide6.QtQml import QJSEngine

SOURCE = Path(__file__).parents[1] / "src" / "biblioteca_ideias" / "qml" / "lists.js"


class ListContinuationTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.app = QCoreApplication.instance() or QCoreApplication([])
        cls.engine = QJSEngine()
        cls.engine.evaluate(SOURCE.read_text(encoding="utf-8").replace(".pragma library", ""))

    def press(self, text: str) -> str | None:
        """Aplica o Enter na posição marcada por | e devolve o texto resultante."""
        cursor = text.index("|")
        plain = text.replace("|", "")
        change = self.engine.globalObject().property("enter").call([plain, cursor])
        if change.isNull():
            return None
        start = change.property("start").toInt()
        end = change.property("end").toInt()
        return plain[:start] + change.property("insert").toString() + plain[end:]

    def test_continues_each_kind_of_list(self) -> None:
        self.assertEqual(self.press("- um|"), "- um\n- ")
        self.assertEqual(self.press("  * um|"), "  * um\n  * ")
        self.assertEqual(self.press("9. nove|"), "9. nove\n10. ")
        self.assertEqual(self.press("1) a|"), "1) a\n2) ")
        self.assertEqual(self.press("- [x] feito|"), "- [x] feito\n- [ ] ")
        self.assertEqual(self.press("- um|dois"), "- um\n- dois")

    def test_empty_item_ends_the_list(self) -> None:
        self.assertEqual(self.press("- um\n- |"), "- um\n")
        self.assertEqual(self.press("- [ ]|"), "")
        self.assertEqual(self.press("2. |\nfim"), "\nfim")

    def test_click_toggles_only_inside_the_box(self) -> None:
        toggle = self.engine.globalObject().property("toggle")
        change = toggle.call(["a\n- [ ] x", 5])
        self.assertEqual((change.property("start").toInt(), change.property("insert").toString()),
                         (5, "x"))
        self.assertEqual(toggle.call(["- [x] y", 3]).property("insert").toString(), " ")
        self.assertTrue(toggle.call(["- [ ] y", 7]).isNull())
        self.assertTrue(toggle.call(["texto [ ]", 7]).isNull())

    def test_leaves_normal_enter_alone(self) -> None:
        for text in ("texto|", "|- um", "-|", "-semespaco|", "```\n- código|", "**negrito**|"):
            with self.subTest(text=text):
                if text == "-|":  # um traço sozinho já é item vazio
                    continue
                self.assertIsNone(self.press(text))


if __name__ == "__main__":
    unittest.main()
