import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.Pane {
    id: sidebar
    required property var app
    signal newCompany()

    component Entry: Controls.ItemDelegate {
        property string target
        Layout.fillWidth: true
        highlighted: sidebar.app.page === target
        onClicked: sidebar.app.page = target
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        Entry { text: "Visão geral"; target: "visao" }
        Entry { text: "Ideias  (" + backend.ideaCount + ")"; target: "ideias" }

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
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            ColumnLayout {
                width: parent.width
                Repeater {
                    model: backend.companies
                    delegate: Entry {
                        required property var modelData
                        text: modelData.titulo
                        target: modelData.id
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
    }
}
