import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Seção recolhível.
ColumnLayout {
    id: section
    property string title
    property string hint
    property bool open: false
    default property alias content: body.data
    signal toggled()
    Layout.fillWidth: true
    spacing: Kirigami.Units.smallSpacing

    Kirigami.Separator { Layout.fillWidth: true }
    Controls.ItemDelegate {
        Layout.fillWidth: true
        text: section.title
        Accessible.name: section.title + (section.open ? ", aberta" : ", recolhida")
        onClicked: { section.open = !section.open; section.toggled() }
        background: Rectangle {
            radius: 6
            color: parent.hovered ? Qt.alpha(Kirigami.Theme.highlightColor, 0.15) : "transparent"
            border.color: parent.visualFocus ? Kirigami.Theme.highlightColor : "transparent"
        }
        contentItem: RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                source: section.open ? "arrow-down" : "arrow-right"
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
            }
            Controls.Label { text: section.title; font.bold: true; font.pixelSize: 16 }
            Controls.Label { Layout.fillWidth: true; text: section.open ? "" : section.hint; opacity: 0.6; elide: Text.ElideRight }
        }
    }
    ColumnLayout {
        id: body
        visible: section.open
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.gridUnit
        spacing: Kirigami.Units.largeSpacing
    }
}
