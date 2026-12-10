import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.Dialog {
    id: dialog
    signal deleteRequested(var item)
    property var task: null
    property string projectId: ""
    property var blockers: []
    property string problem: ""
    // Só tarefas do mesmo projeto podem ser pré-requisito.
    readonly property var candidates: backend.tasks.filter(function(t) {
        return t.projeto === dialog.projectId && (!dialog.task || t.id !== dialog.task.id)
    })

    readonly property var directorates: {
        var project = backend.projects.find(function(p) { return p.id === dialog.projectId })
        var company = project ? project.empresa : ""
        return backend.entries.filter(function(e) {
            return e.status === "diretorias" && e.empresa === company && company !== ""
        })
    }
    // Diretoria removida da pasta continua vinculada até o usuário escolher outra.
    property string missingDirectorate: ""

    modal: true
    closePolicy: Controls.Popup.NoAutoClose
    title: task ? "Editar tarefa" : "Nova tarefa"

    function openFor(item, project) {
        task = item
        problem = ""
        bodyField.reset()
        projectId = item ? item.projeto : project
        blockers = item ? item.bloqueada_por.slice() : []
        nameField.text = item ? item.titulo : ""
        var wanted = item ? item.diretoria : ""
        var found = directorateCombo.model.findIndex(function(d) { return d.id === wanted })
        missingDirectorate = found < 0 ? wanted : ""
        directorateCombo.currentIndex = Math.max(0, found)
        bodyField.text = item ? item.corpo : backend.taskBody
        stateCombo.currentIndex = Math.max(0, backend.taskStates.findIndex(
            function(s) { return item && s.chave === item.estado }))
        open()
        original = snapshot()
        nameField.forceActiveFocus()
    }

    // Esc e Cancelar só descartam texto depois de confirmar.
    property string original
    function snapshot() {
        return JSON.stringify([nameField.text, stateCombo.currentIndex, directorateCombo.currentIndex, dialog.blockers.slice().sort(), bodyField.text])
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
        Controls.TextField { id: nameField; Layout.fillWidth: true; placeholderText: "Nome da tarefa" }
        RowLayout {
            Controls.Label { text: "Estado" }
            Controls.ComboBox {
                id: stateCombo
                Layout.preferredWidth: 180
                model: backend.taskStates
                textRole: "titulo"
            }
            Controls.Label { text: "Diretoria" }
            Controls.ComboBox {
                id: directorateCombo
                Layout.preferredWidth: 220
                model: [{ id: "", titulo: "Nenhuma" }].concat(dialog.directorates)
                textRole: "titulo"
                onActivated: dialog.missingDirectorate = ""
            }
        }
        MarkdownEditor {
            id: bodyField
            subject: nameField.text
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
        Controls.Label { visible: dialog.candidates.length > 0; text: "Depende de" }
        Controls.ScrollView {
            id: dependencyScroll
            visible: dialog.candidates.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 110
            clip: true
            ColumnLayout {
                width: dependencyScroll.availableWidth
                Repeater {
                    model: dialog.candidates
                    delegate: Controls.CheckBox {
                        required property var modelData
                        text: modelData.titulo
                        checked: dialog.blockers.indexOf(modelData.id) >= 0
                        onToggled: {
                            var others = dialog.blockers.filter(function(i) { return i !== modelData.id })
                            dialog.blockers = checked ? others.concat([modelData.id]) : others
                        }
                    }
                }
            }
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
                visible: dialog.task !== null
                onClicked: dialog.deleteRequested(dialog.task)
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
                    var id = backend.saveTask(
                        dialog.task ? dialog.task.id : "", nameField.text, dialog.projectId,
                        backend.taskStates[stateCombo.currentIndex].chave, bodyField.text,
                        dialog.task ? dialog.task.hash : "", dialog.blockers,
                        directorateCombo.currentIndex > 0
                            ? directorateCombo.model[directorateCombo.currentIndex].id
                            : dialog.missingDirectorate)
                    if (id === "") dialog.problem = backend.notice
                    else dialog.close()
                }
            }
        }
    }
}
