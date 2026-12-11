import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Uma janela para diretoria, decisão e documento.
Controls.Dialog {
    id: dialog
    signal deleteRequested(var item)
    property string kind: "documentos"
    property var entry: null
    property string companyId
    property string projectId
    property string problem: ""
    readonly property var names: ({ diretorias: "diretoria", decisoes: "decisão", documentos: "documento" })

    modal: true
    closePolicy: Controls.Popup.NoAutoClose
    title: (entry ? "Editar " : kind === "documentos" ? "Novo " : "Nova ") + names[kind]

    function openFor(newKind, item, company, project) {
        kind = newKind
        entry = item
        problem = ""
        // Ao editar, vale o vínculo do registro, não o da página aberta.
        companyId = item ? item.empresa : company
        projectId = item ? item.projeto : project
        bodyField.reset()
        nameField.text = item ? item.titulo : ""
        bodyField.text = item ? item.corpo : backend.entryBodies[newKind]
        ownerField.text = item ? item.responsavel : ""
        stateCombo.currentIndex = Math.max(0, backend.decisionStates.findIndex(
            function(s) { return item && s.chave === item.estado }))
        open()
        original = snapshot()
        nameField.forceActiveFocus()
    }

    // Esc e Cancelar só descartam texto depois de confirmar.
    property string original
    function snapshot() {
        return JSON.stringify([nameField.text, ownerField.text, stateCombo.currentIndex, bodyField.text])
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
        Controls.TextField { id: nameField; Layout.fillWidth: true; placeholderText: "Nome" }
        Controls.TextField {
            id: ownerField
            visible: dialog.kind === "diretorias"
            Layout.fillWidth: true
            placeholderText: "Diretor responsável (opcional)"
        }
        RowLayout {
            visible: dialog.kind === "decisoes"
            Controls.Label { text: "Estado" }
            Controls.ComboBox {
                id: stateCombo
                Layout.preferredWidth: 180
                model: backend.decisionStates
                textRole: "titulo"
            }
        }
        MarkdownEditor {
            id: bodyField
            subject: nameField.text
            recordId: dialog.entry ? dialog.entry.id : dialog.projectId || dialog.companyId
            extraKinds: dialog.kind === "decisoes"
                        ? [{ chave: "decidir", titulo: "Ajudar a decidir" }] : []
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
                visible: dialog.entry !== null
                onClicked: dialog.deleteRequested(dialog.entry)
            }
            Item { Layout.fillWidth: true }
            Controls.Button { text: "Cancelar"; onClicked: dialog.requestClose() }
            Controls.Button {
                id: saveButton
                text: "Salvar"
                highlighted: true
                Shortcut {
                    sequences: [StandardKey.Save]
                    enabled: dialog.visible
                    onActivated: saveButton.clicked()
                }
                onClicked: {
                    var value = dialog.kind === "diretorias" ? ownerField.text
                        : dialog.kind === "decisoes"
                          ? backend.decisionStates[stateCombo.currentIndex].chave : ""
                    var id = backend.saveEntry(
                        dialog.kind, dialog.entry ? dialog.entry.id : "", nameField.text,
                        dialog.companyId, dialog.projectId, bodyField.text,
                        dialog.entry ? dialog.entry.hash : "", value)
                    if (id === "") dialog.problem = backend.notice
                    else dialog.close()
                }
            }
        }
    }
}
