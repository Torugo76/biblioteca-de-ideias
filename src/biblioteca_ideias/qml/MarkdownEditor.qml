import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "lists.js" as Lists

// Editor usado por ideias, empresas, projetos e tarefas.
ColumnLayout {
    id: editor
    property alias text: area.text
    property alias placeholderText: area.placeholderText
    property string subject  // título do registro, usado na ajuda de IA
    // Com largura suficiente, texto e prévia ficam lado a lado.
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

    // Em janela estreita, os campos extras descem para a segunda linha.
    GridLayout {
        Layout.fillWidth: true
        columns: editor.wide ? 2 : 1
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
            visible: !editor.wide
            text: "Ver prévia"
        }
        }
        RowLayout {
            id: extras
            Layout.alignment: editor.wide ? Qt.AlignRight : Qt.AlignLeft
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
            visible: editor.wide || previewToggle.checked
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
