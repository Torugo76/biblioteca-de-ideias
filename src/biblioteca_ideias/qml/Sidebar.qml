import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.Pane {
    id: sidebar
    required property var app
    signal newCompany()
    signal showDeleted()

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
        Entry { text: "Ideias  (" + sidebar.app.funnelIdeas.length + ")"; target: "ideias" }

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
                    delegate: ColumnLayout {
                        id: companyNode
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 0
                        Entry { text: companyNode.modelData.titulo; target: companyNode.modelData.id }
                        Repeater {
                            model: sidebar.app.projectsOf(companyNode.modelData.id)
                            delegate: Entry {
                                required property var modelData
                                Layout.leftMargin: Kirigami.Units.largeSpacing * 2
                                text: modelData.titulo
                                target: modelData.id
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

        Controls.ItemDelegate {
            Layout.fillWidth: true
            text: "Excluídos  (" + backend.deleted.length + ")"
            onClicked: sidebar.showDeleted()
        }
    }
}
