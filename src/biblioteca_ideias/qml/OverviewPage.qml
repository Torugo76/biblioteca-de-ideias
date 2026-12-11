import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Início: mapa da Matriz, com as empresas e o andamento de cada projeto.
Controls.ScrollView {
    id: page
    required property var app
    contentWidth: availableWidth
    clip: true

    readonly property color line: Qt.alpha(Kirigami.Theme.textColor, 0.35)
    readonly property var orphans: backend.projects.filter(function(p) {
        return page.app.companyById(p.empresa) === null
    })

    ColumnLayout {
        width: page.availableWidth
        spacing: 0

        Rectangle {
            visible: backend.companies.length > 0
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: root.implicitWidth + Kirigami.Units.gridUnit * 3
            implicitHeight: root.implicitHeight + Kirigami.Units.largeSpacing
            radius: 8
            color: "transparent"
            border.color: page.line
            Kirigami.Heading { id: root; anchors.centerIn: parent; level: 2; text: "Matriz" }
        }
        Rectangle {
            visible: backend.companies.length > 0
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 2
            implicitHeight: Kirigami.Units.gridUnit
            color: page.line
        }

        GridLayout {
            id: map
            readonly property int count: backend.companies.length
            // Linhas de ligação só quando todas cabem lado a lado.
            readonly property bool connected: count <= columns
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.maximumWidth: columns * 440
            columns: Math.max(1, Math.min(count, Math.floor(page.availableWidth / 300)))
            columnSpacing: 0
            rowSpacing: Kirigami.Units.largeSpacing

            Repeater {
                model: backend.companies
                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property color tint: page.app.companyColor(modelData.id)
                    readonly property var projects: page.app.projectsOf(modelData.id)
                    readonly property string warning: {
                        // Projeto parado não aparece em "Próximos passos", então não gera alerta.
                        var late = page.app.tasksOfCompany(modelData.id).filter(function(t) {
                            var project = page.app.projectById(t.projeto)
                            return page.app.isOverdue(t) && project !== null && !page.app.isStopped(project)
                        }).length
                        var open = page.app.entriesOf("decisoes", modelData.id, "")
                            .filter(function(e) { return e.estado === "pendente" }).length
                        var parts = []
                        if (late) parts.push(page.app.plural(late, "tarefa atrasada", "tarefas atrasadas"))
                        if (open) parts.push(page.app.plural(open, "decisão pendente", "decisões pendentes"))
                        return parts.join(" · ")
                    }
                    readonly property int stub: map.connected ? Kirigami.Units.gridUnit : 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    implicitHeight: stub + card.implicitHeight

                    Rectangle {
                        visible: map.connected && cell.index > 0
                        width: cell.width / 2 + 1; height: 2; color: page.line
                    }
                    Rectangle {
                        visible: map.connected && cell.index < map.count - 1
                        x: cell.width / 2; width: cell.width / 2; height: 2; color: page.line
                    }
                    Rectangle {
                        visible: map.connected
                        x: cell.width / 2 - 1; width: 2; height: cell.stub; color: page.line
                    }

                    Rectangle {
                        id: card
                        x: Kirigami.Units.smallSpacing
                        y: cell.stub
                        width: cell.width - 2 * x
                        height: cell.height - y
                        implicitHeight: body.implicitHeight + Kirigami.Units.largeSpacing * 2
                        radius: 10
                        color: Kirigami.Theme.alternateBackgroundColor
                        border.color: Qt.alpha(cell.tint, 0.7)

                        ColumnLayout {
                            id: body
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Kirigami.Units.largeSpacing
                            spacing: Kirigami.Units.smallSpacing

                            Controls.ItemDelegate {
                                id: header
                                Layout.fillWidth: true
                                text: cell.modelData.titulo
                                onClicked: page.app.page = cell.modelData.id
                                contentItem: RowLayout {
                                    spacing: Kirigami.Units.largeSpacing
                                    Avatar { name: header.text; tint: cell.tint }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        Controls.Label {
                                            Layout.fillWidth: true
                                            text: header.text
                                            font.bold: true
                                            font.pixelSize: 17
                                            elide: Text.ElideRight
                                        }
                                        Controls.Label {
                                            text: "Fase: " + page.app.stateTitle(cell.modelData.estado)
                                            opacity: 0.6
                                        }
                                        Controls.Label {
                                            visible: text !== ""
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: cell.warning
                                            color: Kirigami.Theme.neutralTextColor
                                        }
                                    }
                                }
                            }

                            Repeater {
                                model: cell.projects
                                delegate: ProjectTile {
                                    required property var modelData
                                    app: page.app
                                    project: modelData
                                }
                            }
                            Controls.Button {
                                visible: cell.projects.length === 0
                                Layout.fillWidth: true
                                text: "+ Primeiro projeto"
                                onClicked: page.app.createProject(cell.modelData.id)
                            }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            visible: backend.companies.length === 0
            Layout.fillWidth: true
            Controls.Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "Comece criando sua primeira empresa. Ideias soltas ficam na Incubadora."
            }
            Controls.Button {
                enabled: backend.ready
                text: "Criar empresa"
                onClicked: page.app.createCompany()
            }
        }

        // Projetos cuja empresa foi removida da pasta continuam alcançáveis.
        Repeater {
            model: page.orphans
            delegate: Controls.ItemDelegate {
                required property var modelData
                Layout.fillWidth: true
                text: "Projeto sem empresa: " + modelData.titulo
                onClicked: page.app.page = modelData.id
            }
        }
        // Tarefa cujo projeto sumiu da pasta só seria achada pela busca.
        Repeater {
            model: backend.tasks.filter(function(t) { return page.app.projectById(t.projeto) === null })
            delegate: Controls.ItemDelegate {
                required property var modelData
                Layout.fillWidth: true
                text: "Tarefa sem projeto: " + modelData.titulo
                onClicked: page.app.openTask(modelData, "")
            }
        }
    }
}
