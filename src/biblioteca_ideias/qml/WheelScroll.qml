import QtQuick

// Rolagem pela roda para listas com interactive: false (o arrasto fica para os cartões).
// MouseArea, e não WheelHandler: no Wayland a roda pode chegar como touchpad, que o
// WheelHandler recusa. Sem botões, cliques e arrastos passam direto.
MouseArea {
    required property Flickable list
    anchors.fill: list
    acceptedButtons: Qt.NoButton
    onWheel: function(wheel) {
        var step = wheel.angleDelta.y ? wheel.angleDelta.y / 2 : wheel.pixelDelta.y
        var limit = Math.max(0, list.contentHeight - list.height)
        list.contentY = Math.max(0, Math.min(limit, list.contentY - step))
    }
}
