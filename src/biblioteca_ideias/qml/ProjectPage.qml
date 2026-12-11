import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: page
    required property var app
    readonly property var project: app.currentProject
    signal editRequested()
    // Cada projeto abre na Visão, não na aba deixada no anterior.
    // Pelo id: recarregar o cofre recria o objeto sem trocar de projeto.
    readonly property string projectId: project ? project.id : ""
    onProjectIdChanged: { tabs.currentIndex = 0; newTask.clear() }
    spacing: Kirigami.Units.smallSpacing

    readonly property var company: project ? app.companyById(project.empresa) : null
    readonly property var tasks: project ? app.tasksOfProject(projectId) : []
    readonly property var steps: project ? app.stepsFor([project]) : []
    readonly property int done: tasks.filter(function(t) { return page.app.taskState(t) === "concluida" }).length

    function addTask() {
        var title = newTask.text.trim()
        if (title && project && backend.saveTask("", title, projectId, "a-fazer", backend.taskBody, "", []))
            newTask.clear()
    }
    function setState(state) {
        Qt.callLater(backend.saveProject, projectId, project.titulo, project.empresa, state,
                     project.corpo, project.hash, "")
    }

    AiDialog {
        id: suggestions
        // O projeto fica fixo enquanto a janela está aberta.
        property string target
        recordId: target
        onAboutToShow: {
            target = page.projectId
            subject = page.project.titulo
            body = page.project.corpo
        }
        onTasksChosen: function(titles) {
            titles.forEach(function(title) {
                backend.saveTask("", title, target, "a-fazer", backend.taskBody, "", [])
            })
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        Avatar {
            name: page.project ? page.project.titulo : ""
            tint: page.app.companyColor(page.company ? page.company.id : "")
            implicitWidth: 52
            implicitHeight: 52
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Kirigami.Heading {
                Layout.fillWidth: true
                level: 1
                wrapMode: Text.WordWrap
                text: page.project ? page.project.titulo : ""
            }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Controls.ToolButton {
                    id: stateButton
                    text: page.project ? page.app.projectStateTitle(page.project.estado) + " ▾" : ""
                    Accessible.name: "Mudar o estado do projeto"
                    onClicked: stateMenu.open()
                    Controls.Menu {
                        id: stateMenu
                        y: stateButton.height
                        Repeater {
                            model: backend.projectStates
                            delegate: Controls.MenuItem {
                                required property var modelData
                                text: modelData.titulo
                                enabled: !!page.project && page.project.estado !== modelData.chave
                                onTriggered: page.setState(modelData.chave)
                            }
                        }
                    }
                }
                Controls.ToolButton {
                    visible: page.company !== null
                    text: page.company ? page.company.titulo : ""
                    onClicked: page.app.page = page.company.id
                }
                Controls.Label {
                    opacity: 0.6
                    text: page.done + " de " + page.app.plural(page.tasks.length, "tarefa", "tarefas")
                }
            }
        }
        Controls.Button {
            text: "Perguntar"
            onClicked: page.app.chat(page.projectId)
        }
        Controls.Button {
            text: "Analisar com IA"
            onClicked: page.app.analyze(page.projectId)
        }
        Controls.ToolButton {
            text: "Editar"
            icon.name: "document-edit"
            Accessible.name: "Editar projeto"
            onClicked: page.editRequested()
        }
    }

    Controls.TabBar {
        id: tabs
        Controls.TabButton { text: "Visão"; width: implicitWidth }
        Controls.TabButton { text: "Tarefas"; width: implicitWidth }
        Controls.TabButton { text: "Decisões"; width: implicitWidth }
        Controls.TabButton { text: "Documentos"; width: implicitWidth }
    }

    StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        currentIndex: tabs.currentIndex

        Controls.ScrollView {
            id: summary
            contentWidth: availableWidth
            clip: true
            GridLayout {
                width: summary.availableWidth
                columns: summary.availableWidth >= 900 ? 2 : 1
                columnSpacing: Kirigami.Units.gridUnit * 2
                rowSpacing: Kirigami.Units.largeSpacing

                // O que se faz.
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    Layout.preferredWidth: 3
                    Layout.minimumWidth: 0
                    spacing: Kirigami.Units.largeSpacing

                    Kirigami.Heading { level: 2; text: "Próximos passos" }
                    RowLayout {
                        Controls.TextField {
                            id: newTask
                            Layout.fillWidth: true
                            placeholderText: "Nova tarefa e Enter"
                            onAccepted: page.addTask()
                        }
                        Controls.Button {
                            text: "Sugerir com IA"
                            onClicked: suggestions.start("tarefas", "Tarefas sugeridas")
                        }
                    }
                    Repeater {
                        model: page.steps
                        delegate: StepRow {
                            required property var modelData
                            app: page.app
                            step: modelData
                        }
                    }
                    Controls.Label {
                        visible: page.steps.length === 0
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        opacity: 0.6
                        text: page.project && page.app.isStopped(page.project)
                              ? "Projeto parado: veja o quadro em Tarefas." : "Nenhuma tarefa aberta."
                    }
                }

                // O que se consulta.
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    Layout.preferredWidth: 2
                    Layout.minimumWidth: 0
                    spacing: Kirigami.Units.largeSpacing

                    Kirigami.Heading { level: 2; text: "Sobre o projeto" }
                    Controls.Label {
                        id: emptyBody
                        readonly property bool shown: page.project !== null
                            && page.app.isBlankBody(page.project.corpo, backend.projectBody)
                        visible: shown
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        text: "Descrição ainda vazia."
                    }
                    Controls.Button {
                        visible: emptyBody.shown
                        text: "Preencher descrição"
                        onClicked: page.editRequested()
                    }
                    TextEdit {
                        visible: !emptyBody.shown
                        Layout.fillWidth: true
                        text: page.project ? backend.pageMarkdown(page.project.titulo, page.project.corpo) : ""
                        onLinkActivated: function(link) {
                            if (link.indexOf("marcar:") === 0)
                                // callLater: salvar recria os dados que este texto mostra.
                                Qt.callLater(backend.toggleCheck, page.project.id,
                                             Number(link.slice(7)), page.project.hash)
                        }
                        HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
                        textFormat: TextEdit.MarkdownText
                        wrapMode: TextEdit.Wrap
                        readOnly: true
                        selectByMouse: true
                        color: Kirigami.Theme.textColor
                    }
                    OriginSection {
                        Layout.fillWidth: true
                        app: page.app
                        record: page.project
                    }
                }
            }
        }
            ColumnLayout {
                Flow {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    Controls.Button {
                        text: "Contar o que aconteceu"
                        onClicked: page.app.boardAI("atualizar", page.projectId)
                    }
                    Controls.Button {
                        text: "Organizar com IA"
                        onClicked: page.app.boardAI("organizar", page.projectId)
                    }
                    Controls.Button {
                        text: "Revisar quadro"
                        onClicked: page.app.boardAI("revisar", page.projectId)
                    }
                    Controls.Button {
                        text: "Por onde começo?"
                        onClicked: page.app.projectAI("comecar", "Por onde começo?", page.projectId)
                    }
                    Controls.Button {
                        text: "Resumo da semana"
                        onClicked: page.app.projectAI("semana", "Resumo da semana", page.projectId)
                    }
                }
                TaskBoard {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    app: page.app
                    companyId: page.project ? page.project.empresa : ""
                    tasks: page.project ? page.app.tasksOfProject(page.project.id) : []
                }
            }
        ColumnLayout {
            Controls.Button {
                text: "Revisar decisões com IA"
                onClicked: page.app.projectAI("decisoes", "Revisão das decisões", page.projectId)
            }
            EntryList {
                Layout.fillWidth: true
                Layout.fillHeight: true
                app: page.app
                kind: "decisoes"
                projectId: page.project ? page.project.id : ""
                newLabel: "Nova decisão"
            }
        }
        EntryList {
            app: page.app
            kind: "documentos"
            projectId: page.project ? page.project.id : ""
            newLabel: "Novo documento"
        }
    }
}
