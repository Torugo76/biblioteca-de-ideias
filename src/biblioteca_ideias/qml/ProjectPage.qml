import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: page
    required property var app
    readonly property var project: app.currentProject
    readonly property var source: project
        ? backend.ideas.find(function(i) { return i.id === page.project.ideia_origem }) || null
        : null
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
            ColumnLayout {
                width: summary.availableWidth
                spacing: Kirigami.Units.largeSpacing

                Controls.Button {
                    visible: page.source !== null
                    text: page.source ? "Ideia de origem: " + page.source.titulo : ""
                    onClicked: page.app.openEditor(page.source)
                }

                TextEdit {
                    Layout.fillWidth: true
                    text: page.project ? backend.safePreviewMarkdown(page.project.corpo) : ""
                    textFormat: TextEdit.MarkdownText
                    wrapMode: TextEdit.Wrap
                    readOnly: true
                    selectByMouse: true
                    color: Kirigami.Theme.textColor
                }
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
