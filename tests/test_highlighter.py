import os
import subprocess
import sys
import unittest
from pathlib import Path

SOURCE = Path(__file__).parents[1] / "src"
SCRIPT = r"""
import sys
from PySide6.QtGui import QFont, QGuiApplication, QTextCharFormat, QTextDocument
from biblioteca_ideias.highlighter import MarkdownHighlighter

app = QGuiApplication(sys.argv)
source = "## Título 🎁\ntexto **forte** e *leve*\n- [x] feito"
document = QTextDocument(source)
highlighter = MarkdownHighlighter(document)
highlighter.rehighlight()

def style(line, position):
    block = document.findBlockByNumber(line)
    found = None
    for item in block.layout().formats():
        if item.start <= position < item.start + item.length:
            found = QTextCharFormat(item.format)
    return found

assert style(0, 3).fontWeight() == QFont.Weight.Bold
assert style(0, 0).fontPointSize() == 1          # "##" some fora da linha do cursor
assert style(1, 8).fontWeight() == QFont.Weight.Bold
assert style(1, 19).fontItalic()
assert style(2, 7).fontStrikeOut()
highlighter.setActiveLine(0)
assert style(0, 0).fontPointSize() != 1          # e volta quando o cursor chega
assert document.toPlainText() == source          # o texto nunca é reescrito
"""


class HighlighterTest(unittest.TestCase):
    def test_styles_text_without_rewriting_it(self) -> None:
        result = subprocess.run(
            [sys.executable, "-c", SCRIPT], capture_output=True, text=True, timeout=60,
            env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "PYTHONPATH": str(SOURCE)},
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
