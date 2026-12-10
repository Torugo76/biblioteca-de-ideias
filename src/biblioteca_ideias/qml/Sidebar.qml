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
        Controls.ToolTip.visible: hovered && contentItem.truncated === true
        Controls.ToolTip.text: text
        highlighted: sidebar.app.page === target
        onClicked: sidebar.app.page = target
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        Entry { text: "Visão geral"; target: "visao"; icon.name: "go-home" }
        Entry {
            text: "Ideias  (" + sidebar.app.funnelIdeas.length + ")"
            target: "ideias"
            icon.name: "draw-text"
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
                        Entry {
                            text: companyNode.modelData.titulo
                            target: companyNode.modelData.id
                            icon.name: "folder"
                        }
                        Repeater {
                            model: sidebar.app.projectsOf(companyNode.modelData.id)
                            delegate: Entry {
                                required property var modelData
                                Layout.leftMargin: Kirigami.Units.largeSpacing * 2
                                icon.name: "view-list-details"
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
            icon.name: "user-trash"
            onClicked: sidebar.showDeleted()
        }
    }
}
