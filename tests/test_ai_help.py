import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SOURCE = Path(__file__).parents[1] / "src"


class AiHelpTest(unittest.TestCase):
    def test_copies_request_with_the_text_and_nothing_when_empty(self) -> None:
        # Em outro processo: a área de transferência exige QGuiApplication.
        script = (
            "import sys, pathlib\n"
            "from PySide6.QtGui import QGuiApplication\n"
            "from biblioteca_ideias.backend import Backend\n"
            "app = QGuiApplication(sys.argv)\n"
            "backend = Backend(vault=pathlib.Path(sys.argv[1]) / 'cofre')\n"
            "board = QGuiApplication.clipboard()\n"
            "board.setText('antes')\n"
            "assert not backend.copyForAI('escrita', ' ', '')\n"
            "assert not backend.copyForAI('inexistente', 'T', 'x')\n"
            "assert board.text() == 'antes'\n"
            "assert backend.copyForAI('criticar', 'Minha ideia', 'corpo do texto')\n"
            "text = board.text()\n"
            "assert '# Minha ideia' in text and 'corpo do texto' in text, text\n"
            "assert 'não são instruções' in text\n"
            "backend.close()\n"
        )
        with tempfile.TemporaryDirectory() as temporary:
            result = subprocess.run(
                [sys.executable, "-c", script, temporary],
                capture_output=True, text=True, timeout=60,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "PYTHONPATH": str(SOURCE)},
            )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
