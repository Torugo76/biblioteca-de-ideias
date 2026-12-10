import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: page
    required property var app
    readonly property var company: app.currentCompany
    signal editRequested()
    signal newProject()
    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        Layout.fillWidth: true
        Kirigami.Heading {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: page.company ? page.company.titulo : ""
        }
        Controls.Label { text: page.company ? page.app.stateTitle(page.company.estado) : "" }
        Controls.Button { text: "Editar empresa"; onClicked: page.editRequested() }
    }

    Controls.TabBar {
        id: tabs
        Controls.TabButton { text: "Resumo"; width: implicitWidth }
        Controls.TabButton { text: "Quadro"; width: implicitWidth }
        Controls.TabButton { text: "Decisões"; width: implicitWidth }
        Controls.TabButton { text: "Documentos"; width: implicitWidth }
        Controls.TabButton { text: "Diretorias"; width: implicitWidth }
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

                OriginSection {
                    Layout.fillWidth: true
                    app: page.app
                    record: page.company
                    showText: true
                }

                TextEdit {
                    Layout.fillWidth: true
                    text: page.company ? backend.safePreviewMarkdown(page.company.corpo) : ""
                    textFormat: TextEdit.MarkdownText
                    wrapMode: TextEdit.Wrap
                    readOnly: true
                    selectByMouse: true
                    color: Kirigami.Theme.textColor
                }


                RowLayout {
                    Layout.fillWidth: true
                    Kirigami.Heading { level: 2; text: "Projetos"; Layout.fillWidth: true }
                    Controls.Button { text: "Novo projeto"; onClicked: page.newProject() }
                }
                Controls.Label {
                    visible: page.company !== null && page.app.projectsOf(page.company.id).length === 0
                    text: "Nenhum projeto ainda."
                    opacity: 0.7
                }
                Repeater {
                    model: page.company ? page.app.projectsOf(page.company.id) : []
                    delegate: Controls.ItemDelegate {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData.titulo + "  —  " + page.app.projectStateTitle(modelData.estado)
                        onClicked: page.app.page = modelData.id
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Kirigami.Heading { level: 2; text: "Ideias desta empresa"; Layout.fillWidth: true }
                    Controls.Button {
                        text: "Nova ideia aqui"
                        onClicked: page.app.openNewIdea(page.company.id, "entrada")
                    }
                }
                Controls.Label {
                    visible: page.company !== null && page.app.ideasOf(page.company.id).length === 0
                    text: "Nenhuma ideia ligada. Ligue uma pelo campo Empresa do editor."
                    opacity: 0.7
                }
                Repeater {
                    model: page.company ? page.app.ideasOf(page.company.id) : []
                    delegate: Controls.ItemDelegate {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData.titulo
                        onClicked: page.app.openEditor(modelData)
                    }
                }
            }
        }
            TaskBoard {
                app: page.app
                showProject: true
            companyId: page.company ? page.company.id : ""
                tasks: page.company ? page.app.tasksOfCompany(page.company.id) : []
            }
        EntryList {
            app: page.app
            kind: "decisoes"
            companyId: page.company ? page.company.id : ""
            newLabel: "Nova decisão"
        }
        EntryList {
            app: page.app
            kind: "documentos"
            companyId: page.company ? page.company.id : ""
            newLabel: "Novo documento"
        }
        EntryList {
            app: page.app
            kind: "diretorias"
            companyId: page.company ? page.company.id : ""
            newLabel: "Nova diretoria"
        }
    }
}
