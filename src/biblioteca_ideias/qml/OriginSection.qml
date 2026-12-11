import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// A ideia que deu origem a uma empresa (esboço inicial) ou a um projeto.
ColumnLayout {
    id: section
    required property var app
    property var record
    property bool showText: false
    readonly property var idea: record ? app.ideaById(record.ideia_origem) : null
    readonly property var candidates: record && !record.ideia_origem
        ? backend.ideas.filter(function(i) {
              return (section.showText ? section.app.companyFromIdea(i.id)
                                       : section.app.projectFromIdea(i.id)) === null
          })
        : []
    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        Layout.fillWidth: true
        Kirigami.Heading {
            level: 2
            visible: section.showText && section.idea !== null
            text: "Esboço inicial"
            Layout.fillWidth: true
        }
        Controls.Button {
            visible: section.idea !== null
            text: section.showText ? "Abrir a ideia"
                  : section.idea ? "Ideia de origem: " + section.idea.titulo : ""
            onClicked: section.app.openEditor(section.idea)
        }
        Controls.Button {
            visible: section.candidates.length > 0
            flat: true
            text: "Ligar ideia de origem ▾"
            onClicked: ideaMenu.open()
            Controls.Menu {
                id: ideaMenu
                Repeater {
                    model: section.candidates
                    delegate: Controls.MenuItem {
                        required property var modelData
                        text: modelData.titulo
                        // callLater: ligar recria a lista, inclusive este item.
                        onTriggered: Qt.callLater(backend.linkOrigin, section.record.id,
                                                  modelData.id, section.record.hash)
                    }
                }
            }
        }
    }
    TextEdit {
        visible: section.showText && section.idea !== null
        Layout.fillWidth: true
        text: section.idea ? backend.pageMarkdown(section.idea.titulo, section.idea.corpo) : ""
        onLinkActivated: function(link) {
            if (link.indexOf("marcar:") === 0)
                Qt.callLater(backend.toggleCheck, section.idea.id,
                             Number(link.slice(7)), section.idea.hash)
        }
        HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
        textFormat: TextEdit.MarkdownText
        wrapMode: TextEdit.Wrap
        readOnly: true
        selectByMouse: true
        color: Kirigami.Theme.textColor
    }
}
