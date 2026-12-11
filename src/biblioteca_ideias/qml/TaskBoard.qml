import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Quadro de tarefas do contexto atual. Mover grava só o estado da tarefa.
Item {
    id: board
    required property var app
    property var tasks: []
    property bool showProject: false
    property string companyId
    readonly property var directorates: companyId ? app.entriesOf("diretorias", companyId, "") : []
    readonly property var shownTasks: filter.currentIndex > 0 && filter.model[filter.currentIndex]
        ? tasks.filter(function(t) { return t.diretoria === filter.model[filter.currentIndex].id })
        : tasks

    RowLayout {
        id: filterRow
        visible: board.directorates.length > 0
        height: visible ? implicitHeight : 0
        Controls.Label { text: "Diretoria" }
        Controls.ComboBox {
            id: filter
            Layout.preferredWidth: 220
            model: [{ id: "", titulo: "Todas" }].concat(board.directorates)
            textRole: "titulo"
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.topMargin: filterRow.height
        spacing: Kirigami.Units.smallSpacing

        Repeater {
            model: backend.taskStates
            delegate: Rectangle {
                id: column
                required property var modelData
                readonly property var items: board.shownTasks.filter(function(t) {
                    return board.app.taskState(t) === column.modelData.chave
                })
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                radius: 6
                color: dropArea.containsDrag ? Kirigami.Theme.hoverColor : Kirigami.Theme.alternateBackgroundColor
                opacity: 1

                DropArea {
                    id: dropArea
                    keys: ["tarefa"]
                    anchors.fill: parent
                    onDropped: function(drop) { board.move(drop.source.task, column.modelData.chave) }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing
                    Controls.Label {
                        text: column.modelData.titulo + "  " + column.items.length
                        font.bold: true
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        ListView {
                            id: cardList
                            anchors.fill: parent
                            clip: true
                            spacing: Kirigami.Units.smallSpacing
                            model: column.items
                            boundsBehavior: Flickable.StopAtBounds
                            // Com o mouse, arrastar move o cartão; a roda continua rolando.
                            interactive: false
                            Controls.ScrollBar.vertical: Controls.ScrollBar {}
                            delegate: Item {
                                id: slot
                                required property var modelData
                                width: ListView.view.width
                                height: card.implicitHeight

                                Kirigami.AbstractCard {
                                    id: card
                                    readonly property var task: slot.modelData
                                    width: slot.width
                                    Drag.keys: ["tarefa"]
                                    Drag.hotSpot.x: width / 2
                                    Drag.hotSpot.y: height / 2
                                    onClicked: board.app.openTask(task, "")

                                    DragHandler {
                                        id: dragHandler
                                        onActiveChanged: {
                                            if (active) card.Drag.active = true
                                            else card.Drag.drop()
                                        }
                                    }
                                    states: State {
                                        when: card.Drag.active
                                        ParentChange { target: card; parent: board }
                                        PropertyChanges { card.z: 10 }
                                    }

                                    contentItem: RowLayout {
                                        Rectangle {
                                            readonly property var project: board.app.projectById(card.task.projeto)
                                            Layout.fillHeight: true
                                            implicitWidth: 4
                                            radius: 2
                                            color: board.app.companyColor(project ? project.empresa : "")
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            CardMeta { Layout.fillWidth: true; progress: card.task.progresso }
                                            Controls.Label {
                                                Layout.fillWidth: true
                                                text: card.task.titulo
                                                wrapMode: Text.WordWrap
                                            }
                                            Controls.Label {
                                                visible: board.showProject
                                                Layout.fillWidth: true
                                                text: board.app.projectName(card.task.projeto)
                                                elide: Text.ElideRight
                                                opacity: 0.7
                                            }
                                            Controls.Label {
                                                readonly property var directorate: board.app.entryById(card.task.diretoria)
                                                visible: directorate !== null
                                                Layout.fillWidth: true
                                                text: directorate ? directorate.titulo : ""
                                                elide: Text.ElideRight
                                                opacity: 0.7
                                            }
                                            Controls.Label {
                                                visible: text !== ""
                                                Layout.fillWidth: true
                                                text: [board.app.dueLabel(card.task), board.app.priorityLabel(card.task)]
                                                      .filter(function(part) { return part }).join(" · ")
                                                elide: Text.ElideRight
                                                color: board.app.isOverdue(card.task) ? Kirigami.Theme.negativeTextColor
                                                                                      : Kirigami.Theme.textColor
                                            }
                                            Controls.Label {
                                                visible: board.app.isBlocked(card.task)
                                                text: "⚠ Bloqueada"
                                                color: Kirigami.Theme.neutralTextColor
                                            }
                                        }
                                        Controls.ToolButton {
                                            text: "⋯"
                                            Accessible.name: "Ações da tarefa"
                                            Layout.alignment: Qt.AlignTop
                                            onClicked: moveMenu.open()
                                            Controls.Menu {
                                                id: moveMenu
                                                Repeater {
                                                    model: [{ chave: "quebrar", titulo: "Quebrar em passos" },
                                                            { chave: "rascunhar", titulo: "Rascunhar" },
                                                            { chave: "pronto", titulo: "Definir \"pronto quando\"" }]
                                                    delegate: Controls.MenuItem {
                                                        required property var modelData
                                                        text: "IA: " + modelData.titulo
                                                        onTriggered: board.app.taskAI(card.task, modelData)
                                                    }
                                                }
                                                Controls.MenuSeparator {}
                                                Repeater {
                                                    model: backend.taskStates
                                                    delegate: Controls.MenuItem {
                                                        required property var modelData
                                                        text: "Mover para " + modelData.titulo
                                                        enabled: modelData.chave !== column.modelData.chave
                                                        onTriggered: board.move(card.task, modelData.chave)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        WheelScroll { list: cardList }
                    }
                }
            }
        }
    }

    // callLater: mover recria os cartões, inclusive o que disparou a ação.
    function move(task, state) {
        if (board.app.taskState(task) !== state)
            Qt.callLater(backend.moveTask, task.id, state, task.hash)
    }
}
