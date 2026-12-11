import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.Dialog {
    id: dialog
    signal deleteRequested(var item)
    property var company: null
    property string problem: ""
    signal saved(string companyId)

    modal: true
    closePolicy: Controls.Popup.NoAutoClose
    property string sourceIdea: ""
    title: company ? "Editar empresa" : sourceIdea ? "Ideia vira empresa" : "Nova empresa"

    function openFor(item) {
        company = item
        sourceIdea = ""
        problem = ""
        bodyField.reset()
        nameField.text = item ? item.titulo : ""
        bodyField.text = item ? item.corpo : backend.companyBody
        instructions.text = item ? item.instrucoes_ia : ""
        var index = item ? backend.companyStates.findIndex(function(s) { return s.chave === item.estado }) : 0
        stateCombo.currentIndex = Math.max(0, index)
        open()
        original = snapshot()
        nameField.forceActiveFocus()
    }

    // O texto completo continua na ideia, exibida como esboço inicial da empresa.
    function openFromIdea(idea) {
        openFor(null)
        sourceIdea = idea.id
        nameField.text = idea.titulo
        bodyField.text = backend.companyBody.replace(
            "## O que é\n\n", "## O que é\n\n" + idea.resumo + "\n")
        original = snapshot()
    }

    // Esc e Cancelar só descartam texto depois de confirmar.
    property string original
    function snapshot() {
        return JSON.stringify([nameField.text, stateCombo.currentIndex, bodyField.text, instructions.text])
    }
    function requestClose() {
        if (snapshot() === original) close()
        else discard.open()
    }
    DiscardDialog {
        id: discard
        onDiscarded: { close(); dialog.close() }
    }

    contentItem: ColumnLayout {
        Keys.onEscapePressed: dialog.requestClose()
        spacing: Kirigami.Units.smallSpacing
        Controls.TextField { id: nameField; Layout.fillWidth: true; placeholderText: "Nome da empresa" }
        RowLayout {
            Controls.Label { text: "Estado" }
            Controls.ComboBox {
                id: stateCombo
                Layout.preferredWidth: 200
                model: backend.companyStates
                textRole: "titulo"
            }
        }
        Controls.TextField {
            id: instructions
            Layout.fillWidth: true
            placeholderText: "Instruções para a IA (opcional): público, tom, orçamento…"
        }
        MarkdownEditor {
            id: bodyField
            subject: nameField.text
            recordId: dialog.company ? dialog.company.id : dialog.sourceIdea
            canFill: true
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
        Controls.Label {
            visible: dialog.problem !== ""
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.negativeTextColor
            text: dialog.problem
        }
        RowLayout {
            Controls.Button {
                text: "Excluir"
                visible: dialog.company !== null
                onClicked: dialog.deleteRequested(dialog.company)
            }
            Item { Layout.fillWidth: true }
            Controls.Button { text: "Cancelar"; onClicked: dialog.requestClose() }
            Controls.Button {
                id: saveButton
                text: "Salvar"
                highlighted: true
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.text: "Ctrl+S"
                Shortcut {
                    sequences: [StandardKey.Save]
                    enabled: dialog.visible
                    onActivated: saveButton.clicked()
                }
                onClicked: {
                    var id = backend.saveCompany(
                        dialog.company ? dialog.company.id : "", nameField.text,
                        backend.companyStates[stateCombo.currentIndex].chave, bodyField.text,
                        dialog.company ? dialog.company.hash : "", dialog.sourceIdea)
                    if (id === "") {
                        dialog.problem = backend.notice
                    } else {
                        backend.assistant.setInstructions(id, instructions.text)
                        dialog.close()
                        dialog.saved(id)
                    }
                }
            }
        }
    }
}
