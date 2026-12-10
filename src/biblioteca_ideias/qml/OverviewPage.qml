import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.ScrollView {
    id: page
    required property var app
    contentWidth: availableWidth
    clip: true

    ColumnLayout {
        width: page.availableWidth
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Heading { level: 2; text: "Empresas" }
        Controls.Label {
            visible: backend.companies.length === 0
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: "Crie a primeira empresa pelo botão Nova empresa. Suas ideias continuam em Ideias."
        }
        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            Repeater {
                model: backend.companies
                delegate: Kirigami.AbstractCard {
                    required property var modelData
                    width: 300
                    onClicked: page.app.page = modelData.id
                    contentItem: ColumnLayout {
                        Controls.Label {
                            Layout.fillWidth: true
                            text: modelData.titulo
                            font.bold: true
                            font.pixelSize: 17
                            wrapMode: Text.WordWrap
                        }
                        Controls.Label {
                            text: page.app.stateTitle(modelData.estado)
                                  + " · " + page.app.projectsOf(modelData.id).length + " projeto(s)"
                                  + " · " + page.app.ideasOf(modelData.id).length + " ideia(s)"
                            opacity: 0.8
                        }
                    }
                }
            }
        }

        // Projetos cuja empresa foi removida da pasta continuam alcançáveis.
        Repeater {
            model: backend.projects.filter(function(p) { return page.app.companyById(p.empresa) === null })
            delegate: Controls.ItemDelegate {
                required property var modelData
                Layout.fillWidth: true
                text: "Projeto sem empresa: " + modelData.titulo
                onClicked: page.app.page = modelData.id
            }
        }

        Kirigami.Heading { level: 2; text: "Tarefas em andamento e bloqueadas" }
        Controls.Label {
            visible: attention.count === 0
            text: "Nada em andamento nem bloqueado."
            opacity: 0.7
        }
        Repeater {
            id: attention
            model: backend.tasks.filter(function(t) {
                return t.estado === "em-andamento" || page.app.isBlocked(t)
                    || page.app.projectById(t.projeto) === null
            })
            delegate: Controls.ItemDelegate {
                required property var modelData
                Layout.fillWidth: true
                text: (page.app.isBlocked(modelData) ? "⚠ Bloqueada: " : "") + modelData.titulo
                      + "  —  " + page.app.projectName(modelData.projeto)
                onClicked: page.app.openTask(modelData, "")
            }
        }

        Kirigami.Heading { level: 2; text: "Decisões pendentes" }
        Controls.Label {
            visible: pending.count === 0
            text: "Nenhuma decisão pendente."
            opacity: 0.7
        }
        Repeater {
            id: pending
            model: backend.entries.filter(function(e) {
                return e.status === "decisoes" && e.estado === "pendente"
            })
            delegate: Controls.ItemDelegate {
                required property var modelData
                readonly property var company: page.app.companyById(page.app.companyOfEntry(modelData))
                Layout.fillWidth: true
                text: modelData.titulo + (company ? "  —  " + company.titulo : "")
                onClicked: page.app.openEntry("decisoes", modelData, "", "")
            }
        }

        Kirigami.Heading { level: 2; text: "Ideias por etapa" }
        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            Repeater {
                model: backend.columns
                delegate: Kirigami.AbstractCard {
                    required property var modelData
                    width: 160
                    onClicked: page.app.page = "ideias"
                    contentItem: ColumnLayout {
                        Controls.Label {
                            text: page.app.ideasFor(modelData.chave).length
                            font.pixelSize: 24
                        }
                        Controls.Label { text: modelData.titulo }
                    }
                }
            }
        }
    }
}
