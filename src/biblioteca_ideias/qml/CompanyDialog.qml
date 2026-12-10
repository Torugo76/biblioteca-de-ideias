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
    title: company ? "Editar empresa" : "Nova empresa"

    function openFor(item) {
        company = item
        problem = ""
        bodyField.reset()
        nameField.text = item ? item.titulo : ""
        bodyField.text = item ? item.corpo : backend.companyBody
        var index = item ? backend.companyStates.findIndex(function(s) { return s.chave === item.estado }) : 0
        stateCombo.currentIndex = Math.max(0, index)
        open()
        nameField.forceActiveFocus()
    }

    contentItem: ColumnLayout {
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
        MarkdownEditor {
            id: bodyField
            subject: nameField.text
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
            Controls.Button { text: "Cancelar"; onClicked: dialog.close() }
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
                        dialog.company ? dialog.company.hash : "")
                    if (id === "") {
                        dialog.problem = backend.notice
                    } else {
                        dialog.close()
                        dialog.saved(id)
                    }
                }
            }
        }
    }
}
