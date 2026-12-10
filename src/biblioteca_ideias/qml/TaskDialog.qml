import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.Dialog {
    id: dialog
    property var task: null
    property string projectId: ""
    property var blockers: []
    property string problem: ""
    // Só tarefas do mesmo projeto podem ser pré-requisito.
    readonly property var candidates: backend.tasks.filter(function(t) {
        return t.projeto === dialog.projectId && (!dialog.task || t.id !== dialog.task.id)
    })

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
        bodyField.text = item ? item.corpo : backend.taskBody
        stateCombo.currentIndex = Math.max(0, backend.taskStates.findIndex(
            function(s) { return item && s.chave === item.estado }))
        open()
        nameField.forceActiveFocus()
    }

    contentItem: ColumnLayout {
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
        }
        MarkdownEditor {
            id: bodyField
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
                    var id = backend.saveTask(
                        dialog.task ? dialog.task.id : "", nameField.text, dialog.projectId,
                        backend.taskStates[stateCombo.currentIndex].chave, bodyField.text,
                        dialog.task ? dialog.task.hash : "", dialog.blockers)
                    if (id === "") dialog.problem = backend.notice
                    else dialog.close()
                }
            }
        }
    }
}
