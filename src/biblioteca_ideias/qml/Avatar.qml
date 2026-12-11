import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// Inicial da empresa na cor dela.
Rectangle {
    id: avatar
    property string name
    property color tint
    property bool solid: false  // fundo cheio, para ler sobre a seleção
    implicitWidth: 40
    implicitHeight: 40
    radius: 10
    color: solid ? tint : Qt.alpha(tint, 0.25)
    border.color: tint
    Controls.Label {
        anchors.centerIn: parent
        text: avatar.name.charAt(0).toUpperCase()
        font.bold: true
        font.pixelSize: Math.max(11, Math.round(avatar.height * 0.45))
        color: avatar.solid ? "white" : Kirigami.Theme.textColor
    }
}
