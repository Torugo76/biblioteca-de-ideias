"""Formatação ao vivo do Markdown no editor.

Só muda a aparência: o texto digitado e gravado continua sendo o mesmo Markdown.
Os marcadores (#, **, *, `, ~~) somem fora da linha em que o cursor está.
"""
from __future__ import annotations

import re

from PySide6.QtCore import Slot
from PySide6.QtGui import QColor, QFont, QSyntaxHighlighter, QTextCharFormat, QTextDocument

HEADING = re.compile(r"^(#{1,6}[ \t]+)(.*)$")
LIST_MARKER = re.compile(r"^[ \t]*(?:[-*+]|\d+[.)])(?:[ \t]+\[[ xX]\])?(?=[ \t]|$)")
DONE = re.compile(r"^[ \t]*[-*+][ \t]+\[[xX]\][ \t]+")
QUOTE = re.compile(r"^[ \t]*>[ \t]?")
FENCE = re.compile(r"^[ \t]*```")
INLINE = (  # (padrão, estilo); os grupos 1 e 3 são marcadores
    (re.compile(r"(`)([^`]+)(`)"), "code"),
    (re.compile(r"(\*\*)(?=\S)(.+?\S|\S)(\*\*)"), "bold"),
    (re.compile(r"(~~)(?=\S)(.+?\S|\S)(~~)"), "strike"),
    (re.compile(r"(?<![*\w])(\*)(?=[^\s*])([^*]*[^\s*]|[^\s*])(\*)(?![*\w])"), "italic"),
)
HEADING_SCALE = (1.7, 1.45, 1.25, 1.1, 1.05, 1.0)


def utf16(text: str, index: int) -> int:
    """O Qt conta posições em UTF-16: um emoji vale por dois."""
    return len(text[:index].encode("utf-16-le")) // 2


class MarkdownHighlighter(QSyntaxHighlighter):
    def __init__(self, document: QTextDocument):
        super().__init__(document)
        self._active = -1

    @Slot(int)
    def setActiveLine(self, line: int) -> None:
        if line == self._active:
            return
        previous, self._active = self._active, line
        for number in (previous, line):
            block = self.document().findBlockByNumber(number)
            if block.isValid():
                self.rehighlightBlock(block)

    def _base_size(self) -> float:
        font = self.document().defaultFont()
        return font.pointSizeF() if font.pointSizeF() > 0 else font.pixelSize() * 0.75

    def _apply(self, text: str, start: int, end: int, change) -> None:
        """Soma um estilo ao que já existe no trecho (negrito dentro de título)."""
        for position in range(utf16(text, start), utf16(text, end)):
            style = self.format(position)
            change(style)
            self.setFormat(position, 1, style)

    def _marker(self, text: str, start: int, end: int) -> None:
        active = self.currentBlock().blockNumber() == self._active
        style = QTextCharFormat()
        if active:
            style.setForeground(QColor(128, 128, 128))
        else:
            style.setForeground(QColor(0, 0, 0, 0))
            style.setFontPointSize(1)
        self.setFormat(utf16(text, start), utf16(text, end) - utf16(text, start), style)

    def highlightBlock(self, text: str) -> None:
        in_code = self.previousBlockState() == 1
        fence = bool(FENCE.match(text))
        self.setCurrentBlockState(int(in_code != fence))
        if in_code or fence:
            self._apply(text, 0, len(text), lambda style: style.setFontFamilies(["monospace"]))
            return

        heading = HEADING.match(text)
        if heading:
            size = self._base_size() * HEADING_SCALE[len(heading.group(1).strip()) - 1]

            def title(style: QTextCharFormat) -> None:
                style.setFontPointSize(size)
                style.setFontWeight(QFont.Weight.Bold)

            self._apply(text, 0, len(text), title)

        if done := DONE.match(text):
            self._apply(text, done.end(), len(text), lambda style: style.setFontStrikeOut(True))
        if marker := (LIST_MARKER.match(text) or QUOTE.match(text)):
            self._apply(text, 0, marker.end(), lambda style: (
                style.setForeground(QColor(61, 174, 233)),
                style.setFontWeight(QFont.Weight.Bold),
            ))

        changes = {
            "bold": lambda style: style.setFontWeight(QFont.Weight.Bold),
            "italic": lambda style: style.setFontItalic(True),
            "strike": lambda style: style.setFontStrikeOut(True),
            "code": lambda style: (
                style.setFontFamilies(["monospace"]),
                style.setBackground(QColor(128, 128, 128, 50)),
            ),
        }
        code_spans: list[tuple[int, int]] = []
        for pattern, name in INLINE:
            for match in pattern.finditer(text):
                if any(a < match.end() and match.start() < b for a, b in code_spans):
                    continue
                if name == "code":
                    code_spans.append(match.span())
                self._apply(text, match.start(2), match.end(2), changes[name])
                self._marker(text, *match.span(1))
                self._marker(text, *match.span(3))
        if heading:
            self._marker(text, *heading.span(1))
