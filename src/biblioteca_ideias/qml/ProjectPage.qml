import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.ScrollView {
    id: page
    required property var app
    readonly property var project: app.currentProject
    readonly property var source: project
        ? backend.ideas.find(function(i) { return i.id === page.project.ideia_origem }) || null
        : null
    signal editRequested()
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
                text: page.project ? page.project.titulo : ""
            }
            Controls.Label { text: page.project ? page.app.projectStateTitle(page.project.estado) : "" }
            Controls.Button { text: "Editar projeto"; onClicked: page.editRequested() }
        }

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
