import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Cartão de projeto com anel de progresso e a próxima tarefa.
Controls.ItemDelegate {
    id: tile
    required property var app
    property var project
    readonly property var tasks: project ? app.tasksOfProject(project.id) : []
    readonly property int done: tasks.filter(function(t) {
        return tile.app.taskState(t) === "concluida"
    }).length
    readonly property var next: project ? app.nextTask(project.id) : null

    // Parado ou encerrado não tem próxima tarefa a oferecer.
    readonly property bool stopped: !!project && app.isStopped(project)
    readonly property bool empty: tasks.length === 0
    readonly property string progress: tasks.length === 0 ? "sem tarefas ainda"
        : next ? "próxima: " + next.titulo
        : done === tasks.length ? "tudo concluído" : "nada pronto para começar"

    Layout.fillWidth: true
    text: project ? project.titulo : ""
    onClicked: app.page = project.id

    background: Rectangle {
        radius: 8
        color: tile.hovered ? Qt.alpha(Kirigami.Theme.highlightColor, 0.15) : Kirigami.Theme.backgroundColor
        border.color: tile.hovered || tile.visualFocus ? Kirigami.Theme.highlightColor
                                                       : Qt.alpha(Kirigami.Theme.textColor, 0.2)
    }
    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        // Sem tarefas, um anel "0/0" parece defeito.
        Kirigami.Icon {
            visible: tile.empty
            source: "view-list-details"
            opacity: 0.5
            implicitWidth: 44
            implicitHeight: 44
        }
        Canvas {
            id: ring
            visible: !tile.empty
            readonly property real part: tile.tasks.length ? tile.done / tile.tasks.length : 0
            readonly property color fill: Kirigami.Theme.positiveTextColor
            readonly property color track: Qt.alpha(Kirigami.Theme.textColor, 0.2)
            implicitWidth: 44
            implicitHeight: 44
            onPartChanged: requestPaint()
            onFillChanged: requestPaint()
            onTrackChanged: requestPaint()
            onPaint: {
                var c = getContext("2d")
                c.reset()
                c.lineWidth = 5
                c.strokeStyle = track
                c.beginPath(); c.arc(22, 22, 18, 0, 2 * Math.PI); c.stroke()
                if (part > 0) {
                    c.strokeStyle = fill
                    c.beginPath(); c.arc(22, 22, 18, -Math.PI / 2, 2 * Math.PI * part - Math.PI / 2); c.stroke()
                }
            }
            Controls.Label {
                anchors.centerIn: parent
                text: tile.done + "/" + tile.tasks.length
                font.pixelSize: 11
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Controls.Label { Layout.fillWidth: true; text: tile.text; elide: Text.ElideRight; font.bold: true }
            Controls.Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                opacity: 0.6
                text: !tile.project ? ""
                      : tile.app.projectStateTitle(tile.project.estado)
                        + (tile.stopped ? "" : " · " + tile.progress)
            }
        }
        Controls.ToolButton {
            visible: tile.empty && !tile.stopped
            icon.name: "list-add"
            text: "Criar primeira tarefa"
            display: Controls.AbstractButton.IconOnly
            Controls.ToolTip.visible: hovered
            Controls.ToolTip.text: text
            Accessible.name: "Criar primeira tarefa"
            onClicked: tile.app.openTask(null, tile.project.id)
        }
    }
}
