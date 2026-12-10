import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.ScrollView {
    id: page
    required property var app
    readonly property var company: app.currentCompany
    signal editRequested()
    signal newProject()
    contentWidth: availableWidth
    clip: true

    ColumnLayout {
        width: page.availableWidth
        spacing: Kirigami.Units.largeSpacing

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
                onClicked: page.app.openNewIdea(page.company.id)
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
