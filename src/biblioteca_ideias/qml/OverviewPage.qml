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
                                  + " · " + page.app.ideasOf(modelData.id).length + " ideia(s)"
                            opacity: 0.8
                        }
                    }
                }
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
