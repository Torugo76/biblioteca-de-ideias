import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "lists.js" as Lists

// Editor usado por ideias, empresas, projetos e tarefas.
ColumnLayout {
    id: editor
    // Não é alias: repintar a formatação emite textChanged sem mudar o texto,
    // e isso não pode contar como edição.
    property string text
    onTextChanged: if (area.text !== text) area.text = text
    property alias placeholderText: area.placeholderText
    property string subject  // título do registro, usado na ajuda de IA
    // O texto já aparece formatado; a prévia é opcional, ao lado se couber.
    readonly property bool wide: width >= 840
    default property alias extraControls: extras.data
    spacing: Kirigami.Units.smallSpacing

    function reset() {
        previewToggle.checked = false
        copied.visible = false
    }

    function prefixLine(prefix) {
        var start = area.text.lastIndexOf("\n", area.cursorPosition - 1) + 1
        area.insert(start, prefix)
        area.forceActiveFocus()
    }

    function bold() {
        var start = area.selectionStart
        var selected = area.selectedText
        area.remove(start, area.selectionEnd)
        area.insert(start, "**" + selected + "**")
        area.select(start + 2, start + 2 + selected.length)
        area.forceActiveFocus()
    }

    component Tool: Controls.ToolButton {
        property string hint
        Controls.ToolTip.visible: hovered
        Controls.ToolTip.text: hint
        focusPolicy: Qt.NoFocus
    }

    // Campos do registro numa linha, formatação em outra: juntos estouravam o diálogo.
    RowLayout {
        id: extras
    }

    RowLayout {
        Tool { text: "Título"; hint: "Ctrl+T"; onClicked: editor.prefixLine("## ") }
        Tool { text: "Lista"; hint: "Ctrl+L"; onClicked: editor.prefixLine("- ") }
        Tool { text: "Checklist"; hint: "Ctrl+Shift+L"; onClicked: editor.prefixLine("- [ ] ") }
        Tool { text: "Negrito"; hint: "Ctrl+B"; onClicked: editor.bold() }
        Tool {
            text: "Ajuda de IA"
            hint: "Copia o texto com um pedido, para você colar"
            onClicked: aiMenu.open()
            Controls.Menu {
                id: aiMenu
                Repeater {
                    model: backend.aiPrompts
                    delegate: Controls.MenuItem {
                        required property var modelData
                        text: modelData.titulo
                        onTriggered: copied.visible =
                            backend.copyForAI(modelData.chave, editor.subject, area.text)
                    }
                }
            }
        }
        Controls.Label { id: copied; visible: false; text: "Copiado"; opacity: 0.7 }
        Controls.CheckBox {
            id: previewToggle
            text: "Ver prévia"
            focusPolicy: Qt.NoFocus
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Controls.ScrollView {
            visible: editor.wide || !previewToggle.checked
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            Controls.TextArea {
                id: area
                TapHandler {
                    onTapped: function(point) {
                        var change = Lists.toggle(area.text,
                            area.positionAt(point.position.x, point.position.y))
                        if (change === null) return
                        var cursor = area.cursorPosition
                        area.remove(change.start, change.start + 1)
                        area.insert(change.start, change.insert)
                        area.cursorPosition = cursor
                    }
                }
                // Aparência apenas: o Markdown digitado não é reescrito.
                property var formatter: null
                onTextChanged: editor.text = text
                Component.onCompleted: formatter = backend.liveFormat(textDocument)
                function markLine() {
                    if (formatter)
                        formatter.setActiveLine(activeFocus
                            ? text.substring(0, cursorPosition).split("\n").length - 1 : -1)
                }
                onCursorPositionChanged: Qt.callLater(markLine)
                onActiveFocusChanged: Qt.callLater(markLine)
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                Keys.onPressed: function(event) {
                    var control = event.modifiers & Qt.ControlModifier
                    var shift = event.modifiers & Qt.ShiftModifier
                    if (control && event.key === Qt.Key_B) editor.bold()
                    else if (control && event.key === Qt.Key_T) editor.prefixLine("## ")
                    else if (control && event.key === Qt.Key_L)
                        editor.prefixLine(shift ? "- [ ] " : "- ")
                    else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                             && !control && !shift && selectedText === "") {
                        var change = Lists.enter(text, cursorPosition)
                        if (change === null) return
                        if (change.end > change.start) remove(change.start, change.end)
                        if (change.insert !== "") insert(change.start, change.insert)
                    } else return
                    event.accepted = true
                }
            }
        }
        Controls.ScrollView {
            id: preview
            visible: previewToggle.checked
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            contentWidth: availableWidth
            clip: true
            TextEdit {
                width: preview.availableWidth
                text: backend.safePreviewMarkdown(area.text)
                textFormat: TextEdit.MarkdownText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                color: Kirigami.Theme.textColor
                onLinkActivated: function(link) { /* prévia passiva */ }
            }
        }
    }
}
