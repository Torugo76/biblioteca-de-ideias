import QtCore
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.Pane {
    id: sidebar
    required property var app
    signal newCompany()
    signal showDeleted()
    readonly property int rowHeight: Kirigami.Units.gridUnit * 2
    readonly property int labelHeight: Math.round(Kirigami.Units.gridUnit * 1.4)
    readonly property int indent: 20
    property real preferredWidth: 270
    property var closed: []

    // Largura e empresas fechadas são lembradas neste computador.
    Settings {
        id: remembered
        category: "barra"
        property real largura: 270
        property string fechadas: "[]"
    }
    Component.onCompleted: {
        preferredWidth = Math.max(220, Math.min(460, remembered.largura))
        try { closed = JSON.parse(remembered.fechadas).slice() } catch (error) { closed = [] }
    }

    function setOpen(companyId, open) {
        var next = closed.filter(function(id) { return id !== companyId })
        if (!open) next.push(companyId)
        closed = next
        remembered.fechadas = JSON.stringify(next)
    }

    // O projeto aberto nunca fica escondido numa empresa fechada.
    Connections {
        target: sidebar.app
        function onPageChanged() {
            var project = sidebar.app.projectById(sidebar.app.page)
            if (project && sidebar.closed.indexOf(project.empresa) >= 0) sidebar.setOpen(project.empresa, true)
        }
    }

    function openTasks(projectId) {
        return app.tasksOfProject(projectId).filter(function(t) {
            return sidebar.app.taskState(t) !== "concluida"
        }).length
    }

    function askMove(project, company) {
        if (!project || project.empresa === company.id) return
        moveDialog.project = project
        moveDialog.company = company
        moveDialog.open()
    }

    // Um galho: linha vertical até o próximo irmão e traço até a primeira linha do conteúdo.
    component Branch: Item {
        id: branch
        property bool last
        property int mid: sidebar.rowHeight / 2
        default property alias content: body.data
        readonly property color line: Qt.alpha(Kirigami.Theme.textColor, 0.35)
        Layout.fillWidth: true
        implicitHeight: body.implicitHeight
        Rectangle { x: 11; width: 2; height: branch.last ? branch.mid + 1 : branch.height; color: branch.line }
        Rectangle { x: 11; y: branch.mid - 1; width: sidebar.indent - 8; height: 2; color: branch.line }
        ColumnLayout { id: body; x: sidebar.indent; width: branch.width - x; spacing: 0 }
    }

    // Linha da barra: só a selecionada (ou sob o mouse) tem fundo.
    component Entry: Controls.ItemDelegate {
        id: entry
        property string target
        property string iconName
        property string initial
        property color tint
        property bool dropping
        // Não é a propriedade padrão: gestos e menus precisam ficar na linha inteira.
        property alias trailing: tail.data
        readonly property color ink: highlighted ? Kirigami.Theme.highlightedTextColor
                                                 : Kirigami.Theme.textColor
        Layout.fillWidth: true
        Layout.preferredHeight: sidebar.rowHeight
        leftPadding: 3
        rightPadding: 3
        Controls.ToolTip.visible: hovered && label.truncated
        Controls.ToolTip.text: text
        highlighted: sidebar.app.page === target
        onClicked: if (target !== "") sidebar.app.page = target
        background: Rectangle {
            radius: 6
            color: entry.highlighted ? Kirigami.Theme.highlightColor
                   : entry.hovered ? Qt.alpha(Kirigami.Theme.highlightColor, 0.18) : "transparent"
            border.width: entry.dropping || entry.visualFocus ? 2 : 0
            border.color: Kirigami.Theme.highlightColor
        }
        contentItem: RowLayout {
            spacing: Kirigami.Units.smallSpacing * 2
            Avatar {
                visible: entry.initial !== ""
                solid: true
                name: entry.initial
                tint: entry.tint
                radius: 5
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
            }
            Kirigami.Icon {
                visible: entry.iconName !== ""
                source: entry.iconName
                isMask: true
                color: entry.ink
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
            }
            Controls.Label {
                id: label
                Layout.fillWidth: true
                text: entry.text
                color: entry.ink
                elide: Text.ElideRight
            }
            RowLayout { id: tail; spacing: 0 }
        }
    }

    component Small: Controls.ToolButton {
        display: Controls.AbstractButton.IconOnly
        implicitWidth: 24
        implicitHeight: 24
        padding: 2
        Accessible.name: text
        Controls.ToolTip.visible: hovered
        Controls.ToolTip.text: text
    }

    component Count: Controls.Label {
        property bool selected
        opacity: 0.6
        rightPadding: Kirigami.Units.smallSpacing
        color: selected ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        Entry { text: "Início"; target: "visao"; iconName: "go-home" }
        Entry {
            id: incubator
            text: "Incubadora"
            target: "ideias"
            iconName: "draw-text"
            trailing: Count { text: sidebar.app.funnelIdeas.length; selected: incubator.highlighted }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.largeSpacing
            Controls.Label { text: "Empresas"; font.bold: true; Layout.fillWidth: true }
            Controls.ToolButton {
                text: "+"
                enabled: backend.ready
                Accessible.name: "Nova empresa"
                onClicked: sidebar.newCompany()
            }
        }

        Controls.ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            ColumnLayout {
                width: scroll.availableWidth
                spacing: 0  // as linhas da árvore precisam se tocar
                Repeater {
                    model: backend.companies
                    delegate: Branch {
                        id: companyNode
                        required property var modelData
                        required property int index
                        readonly property var projects: sidebar.app.projectsOf(modelData.id)
                        readonly property bool open: sidebar.closed.indexOf(modelData.id) < 0
                        last: index === backend.companies.length - 1

                        Entry {
                            id: companyEntry
                            text: companyNode.modelData.titulo
                            target: companyNode.modelData.id
                            initial: companyNode.modelData.titulo
                            tint: sidebar.app.companyColor(companyNode.modelData.id)
                            dropping: drop.containsDrag
                            trailing: [
                            Small {
                                visible: companyHover.hovered
                                text: "Novo projeto"
                                icon.name: "list-add"
                                onClicked: sidebar.app.createProject(companyNode.modelData.id)
                            },
                            Small {
                                visible: companyNode.projects.length > 0
                                text: companyNode.open ? "Recolher projetos" : "Mostrar projetos"
                                icon.name: companyNode.open ? "arrow-down" : "arrow-right"
                                onClicked: sidebar.setOpen(companyNode.modelData.id, !companyNode.open)
                            }
                            ]
                            HoverHandler { id: companyHover }
                            TapHandler { acceptedButtons: Qt.RightButton; onTapped: companyMenu.popup() }
                            DropArea {
                                id: drop
                                keys: ["projeto"]
                                anchors.fill: parent
                                onDropped: sidebar.askMove(ghost.project, companyNode.modelData)
                            }
                            Controls.Menu {
                                id: companyMenu
                                Controls.MenuItem {
                                    text: "Editar empresa"
                                    onTriggered: sidebar.app.editCompany(companyNode.modelData)
                                }
                                Controls.MenuItem {
                                    text: "Novo projeto"
                                    onTriggered: sidebar.app.createProject(companyNode.modelData.id)
                                }
                                Controls.Menu {
                                    id: colorMenu
                                    title: "Cor"
                                    Repeater {
                                        model: ["Rosa", "Laranja", "Amarelo", "Verde", "Turquesa", "Azul",
                                                "Roxo", "Lilás"]
                                        delegate: Controls.MenuItem {
                                            required property string modelData
                                            required property int index
                                            text: modelData
                                            // callLater: salvar recria o menu.
                                            onTriggered: Qt.callLater(backend.setCompanyColor,
                                                companyNode.modelData.id, backend.companyColors[index],
                                                companyNode.modelData.hash)
                                        }
                                    }
                                    Controls.MenuItem {
                                        text: "Automática"
                                        onTriggered: Qt.callLater(backend.setCompanyColor,
                                            companyNode.modelData.id, "", companyNode.modelData.hash)
                                    }
                                }
                                Controls.MenuSeparator {}
                                Controls.MenuItem {
                                    text: "Excluir…"
                                    onTriggered: sidebar.app.confirmDelete(companyNode.modelData, null)
                                }
                            }
                        }

                        Branch {
                            visible: companyNode.open && companyNode.projects.length > 0
                            last: true
                            mid: sidebar.labelHeight / 2
                            Controls.Label {
                                Layout.fillWidth: true
                                Layout.preferredHeight: sidebar.labelHeight
                                leftPadding: 3
                                verticalAlignment: Text.AlignVCenter
                                text: "Projetos"
                                font: Kirigami.Theme.smallFont
                                opacity: 0.6
                            }
                            Repeater {
                                model: companyNode.projects
                                delegate: Branch {
                                    id: projectNode
                                    required property var modelData
                                    required property int index
                                    last: index === companyNode.projects.length - 1
                                    Entry {
                                        id: projectEntry
                                        iconName: "view-list-details"
                                        text: projectNode.modelData.titulo
                                        target: projectNode.modelData.id
                                        trailing: Count {
                                            readonly property int open: sidebar.openTasks(projectNode.modelData.id)
                                            visible: open > 0
                                            text: open
                                            selected: projectEntry.highlighted
                                        }
                                        TapHandler { acceptedButtons: Qt.RightButton; onTapped: projectMenu.popup() }
                                        // Arrastar até outra empresa move o projeto, depois de confirmar.
                                        DragHandler {
                                            target: null
                                            onActiveChanged: {
                                                if (active) ghost.project = projectNode.modelData
                                                else { ghost.Drag.drop(); ghost.project = null }
                                            }
                                            onCentroidChanged: if (active) {
                                                var point = ghost.parent.mapFromItem(null, centroid.scenePosition.x,
                                                                                     centroid.scenePosition.y)
                                                ghost.x = point.x
                                                ghost.y = point.y
                                            }
                                        }
                                        Controls.Menu {
                                            id: projectMenu
                                            Controls.MenuItem {
                                                text: "Editar projeto"
                                                onTriggered: sidebar.app.editProject(projectNode.modelData)
                                            }
                                            Controls.MenuItem {
                                                text: "Nova tarefa"
                                                onTriggered: sidebar.app.openTask(null, projectNode.modelData.id)
                                            }
                                            Controls.MenuSeparator {}
                                            Controls.MenuItem {
                                                text: "Excluir…"
                                                onTriggered: sidebar.app.confirmDelete(projectNode.modelData, null)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Controls.Label {
                    visible: backend.companies.length === 0
                    text: "Nenhuma empresa ainda."
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    opacity: 0.7
                }
            }
        }

        Entry {
            text: "Excluídos"
            iconName: "user-trash"
            trailing: Count { visible: backend.deleted.length > 0; text: backend.deleted.length }
            onClicked: sidebar.showDeleted()
        }
    }

    // O que acompanha o mouse durante o arrasto.
    Rectangle {
        id: ghost
        property var project: null
        visible: project !== null
        Drag.active: visible
        Drag.keys: ["projeto"]  // não cai nos quadros de tarefas e ideias
        z: 100
        width: ghostLabel.implicitWidth + Kirigami.Units.largeSpacing * 2
        height: sidebar.rowHeight
        radius: 6
        color: Kirigami.Theme.highlightColor
        opacity: 0.9
        Controls.Label {
            id: ghostLabel
            anchors.centerIn: parent
            text: ghost.project ? ghost.project.titulo : ""
            color: Kirigami.Theme.highlightedTextColor
        }
    }
    Connections {
        target: backend
        function onProjectsChanged() { ghost.project = null }
    }

    // Borda arrastável.
    MouseArea {
        parent: sidebar
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: 6
        z: 50
        cursorShape: Qt.SplitHCursor
        preventStealing: true
        onPositionChanged: function(mouse) {
            sidebar.preferredWidth = Math.max(220, Math.min(460, mapToItem(sidebar, mouse.x, 0).x))
        }
        onReleased: remembered.largura = sidebar.preferredWidth
    }

    Controls.Dialog {
        id: moveDialog
        property var project: null
        property var company: null
        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: "Mover projeto?"
        width: Math.min(460, parent ? parent.width - 48 : 460)
        standardButtons: Controls.Dialog.Ok | Controls.Dialog.Cancel
        onAccepted: {
            sidebar.setOpen(company.id, true)  // o projeto movido continua à vista
            Qt.callLater(backend.saveProject, project.id, project.titulo, company.id,
                         project.estado, project.corpo, project.hash, "")
        }
        Controls.Label {
            width: parent.width
            wrapMode: Text.WordWrap
            text: moveDialog.project && moveDialog.company
                  ? "“" + moveDialog.project.titulo + "” passa para " + moveDialog.company.titulo
                    + ". As tarefas vão junto; confira depois a diretoria de cada uma." : ""
        }
    }
}
