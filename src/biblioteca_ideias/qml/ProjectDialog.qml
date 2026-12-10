import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.Dialog {
    id: dialog
    signal deleteRequested(var item)
    property var project: null
    property string sourceIdea: ""
    property string problem: ""
    signal saved(string projectId)

    modal: true
    closePolicy: Controls.Popup.NoAutoClose
    title: project ? "Editar projeto" : sourceIdea ? "Promover ideia a projeto" : "Novo projeto"

    // Empresa que sumiu da pasta continua vinculada até o usuário escolher outra.
    property string missingCompany: ""

    function fill(name, companyId, state, body) {
        problem = ""
        bodyField.reset()
        nameField.text = name
        bodyField.text = body
        var index = companyCombo.model.findIndex(function(c) { return c.id === companyId })
        missingCompany = index < 0 ? companyId : ""
        companyCombo.currentIndex = Math.max(0, index)
        stateCombo.currentIndex = Math.max(0, backend.projectStates.findIndex(
            function(s) { return s.chave === state }))
        open()
        original = snapshot()
        nameField.forceActiveFocus()
    }

    function openFor(item, companyId) {
        project = item
        sourceIdea = ""
        fill(item ? item.titulo : "", item ? item.empresa : companyId,
             item ? item.estado : "", item ? item.corpo : backend.projectBody)
    }

    function openFromIdea(idea) {
        project = null
        sourceIdea = idea.id
        // O texto completo continua só na ideia; aqui entra apenas o resumo.
        fill(idea.titulo, idea.empresa, "",
             backend.projectBody.replace("## Objetivo\n\n", "## Objetivo\n\n" + idea.resumo + "\n"))
    }

    // Esc e Cancelar só descartam texto depois de confirmar.
    property string original
    function snapshot() {
        return JSON.stringify([nameField.text, companyCombo.currentIndex, stateCombo.currentIndex, bodyField.text])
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
        Controls.TextField { id: nameField; Layout.fillWidth: true; placeholderText: "Nome do projeto" }
        RowLayout {
            Controls.Label { text: "Empresa" }
            Controls.ComboBox {
                id: companyCombo
                Layout.preferredWidth: 220
                model: [{ id: "", titulo: "Escolha…" }].concat(backend.companies)
                textRole: "titulo"
                onActivated: dialog.missingCompany = ""
            }
            Controls.Label { text: "Estado" }
            Controls.ComboBox {
                id: stateCombo
                Layout.preferredWidth: 180
                model: backend.projectStates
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
                visible: dialog.project !== null
                onClicked: dialog.deleteRequested(dialog.project)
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
                    var companyId = companyCombo.currentIndex > 0
                        ? companyCombo.model[companyCombo.currentIndex].id : dialog.missingCompany
                    var id = backend.saveProject(
                        dialog.project ? dialog.project.id : "", nameField.text, companyId,
                        backend.projectStates[stateCombo.currentIndex].chave, bodyField.text,
                        dialog.project ? dialog.project.hash : "", dialog.sourceIdea)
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
