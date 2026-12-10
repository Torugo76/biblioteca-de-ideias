import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: page
    required property var app
    readonly property var project: app.currentProject
    signal editRequested()
    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        Layout.fillWidth: true
        Kirigami.Heading {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: page.project ? page.project.titulo : ""
        }
        Controls.Label { text: page.project ? page.app.projectStateTitle(page.project.estado) : "" }
        Controls.Button { text: "Editar projeto"; onClicked: page.editRequested() }
    }

    Controls.TabBar {
        id: tabs
        Controls.TabButton { text: "Resumo"; width: implicitWidth }
        Controls.TabButton { text: "Quadro"; width: implicitWidth }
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
            RowLayout {
                width: summary.availableWidth
                spacing: Kirigami.Units.gridUnit * 2

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 820
                    Layout.alignment: Qt.AlignTop
                    spacing: Kirigami.Units.largeSpacing

                    OriginSection {
                        Layout.fillWidth: true
                        app: page.app
                        record: page.project
                        visible: page.project !== null && (!page.project.ideia_origem || summary.availableWidth < 760)
                    }

                    TextEdit {
                        Layout.fillWidth: true
                        text: page.project ? backend.pageMarkdown(page.project.titulo, page.project.corpo) : ""
                        textFormat: TextEdit.MarkdownText
                        wrapMode: TextEdit.Wrap
                        readOnly: true
                        selectByMouse: true
                        color: Kirigami.Theme.textColor
                    }
                }
                InfoPanel {
                    visible: summary.availableWidth >= 760
                    Layout.preferredWidth: 240
                    Layout.maximumWidth: 240
                    Layout.alignment: Qt.AlignTop
                    rows: {
                        if (!page.project) return []
                        var company = page.app.companyById(page.project.empresa)
                        var idea = page.app.ideaById(page.project.ideia_origem)
                        var rows = [
                            { rotulo: "Estado", valor: page.app.projectStateTitle(page.project.estado) },
                            { rotulo: "Empresa", valor: company ? company.titulo : "Sem empresa",
                              abrir: company ? function() { page.app.page = company.id } : null },
                            { rotulo: "Tarefas",
                              valor: page.app.taskSummary(page.app.tasksOfProject(page.project.id)) }
                        ]
                        if (idea) rows.push({ rotulo: "Ideia de origem", valor: idea.titulo,
                                              abrir: function() { page.app.openEditor(idea) } })
                        return rows
                    }
                }
                Item { Layout.fillWidth: true }
            }
        }
            ColumnLayout {
                RowLayout {
                    Item { Layout.fillWidth: true }
                    Controls.Button {
                        text: "Nova tarefa"
                        onClicked: page.app.openTask(null, page.project.id)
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
        EntryList {
            app: page.app
            kind: "decisoes"
            projectId: page.project ? page.project.id : ""
            newLabel: "Nova decisão"
        }
        EntryList {
            app: page.app
            kind: "documentos"
            projectId: page.project ? page.project.id : ""
            newLabel: "Novo documento"
        }
    }
}
