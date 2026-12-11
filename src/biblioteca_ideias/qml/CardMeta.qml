import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Rodapé de cartão: selo de estado e progresso do checklist.
RowLayout {
    id: meta
    property string progress
    property string badge
    readonly property var parts: progress.split("/")
    visible: progress !== "" || badge !== ""
    spacing: Kirigami.Units.smallSpacing

    Rectangle {
        visible: meta.badge !== ""
        radius: height / 2
        color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g,
                       Kirigami.Theme.highlightColor.b, 0.18)
        implicitWidth: badgeLabel.implicitWidth + 16
        implicitHeight: badgeLabel.implicitHeight + 4
        Controls.Label { id: badgeLabel; anchors.centerIn: parent; text: meta.badge; font.pixelSize: 11 }
    }
    Controls.ProgressBar {
        visible: meta.progress !== ""
        Layout.fillWidth: true
        from: 0
        to: Number(meta.parts[1] || 1)
        value: Number(meta.parts[0] || 0)
    }
    Controls.Label { visible: meta.progress !== ""; text: meta.progress; font.pixelSize: 11 }
}
