import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Uma linha de "Próximos passos": concluir, abrir ou começar a tarefa.
RowLayout {
    id: row
    required property var app
    property var step  // { tarefa, projeto, motivo, filha }
    property bool showProject: false
    readonly property var task: step.tarefa
    Layout.fillWidth: true
    Layout.leftMargin: step.filha ? Kirigami.Units.gridUnit * 2 : 0

    // Cadeado explica melhor que uma caixa que não marca.
    Kirigami.Icon {
        visible: row.step.motivo !== ""
        source: "object-locked"
        Layout.preferredWidth: check.implicitWidth
        Layout.preferredHeight: Kirigami.Units.iconSizes.small
    }
    Controls.CheckBox {
        id: check
        visible: row.step.motivo === ""
        Accessible.name: "Concluir " + row.task.titulo
        Controls.ToolTip.visible: hovered
        Controls.ToolTip.text: "Concluir tarefa"
        onClicked: row.app.completeTask(row.task)
    }
    Controls.ItemDelegate {
        id: open
        Layout.fillWidth: true
        text: row.task.titulo
        onClicked: row.app.openTask(row.task, "")
        contentItem: RowLayout {
            spacing: Kirigami.Units.largeSpacing
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Controls.Label { Layout.fillWidth: true; text: open.text; elide: Text.ElideRight }
                Controls.Label {
                    visible: text !== ""
                    Layout.fillWidth: true
                    text: row.step.motivo
                    elide: Text.ElideRight
                    color: Kirigami.Theme.neutralTextColor
                }
            }
            Controls.Label {
                visible: text !== ""
                text: [row.app.dueLabel(row.task), row.app.priorityLabel(row.task)]
                      .filter(function(part) { return part }).join(" · ")
                color: row.app.isOverdue(row.task) ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
            }
            Controls.Label {
                visible: row.showProject
                Layout.maximumWidth: open.width * 0.4
                text: row.step.projeto
                elide: Text.ElideRight
                opacity: 0.6
            }
        }
    }
    Controls.ToolButton {
        visible: row.step.motivo === "" && row.app.taskState(row.task) === "a-fazer"
        text: "Começar"
        Accessible.name: "Começar " + row.task.titulo
        onClicked: Qt.callLater(backend.moveTask, row.task.id, "em-andamento", row.task.hash)
    }
}
