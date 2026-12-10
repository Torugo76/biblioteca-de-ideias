import QtQuick
import QtQuick.Controls as Controls

Controls.Dialog {
    title: "Descartar alterações?"
    modal: true
    anchors.centerIn: parent
    standardButtons: Controls.Dialog.Discard | Controls.Dialog.Cancel
    Controls.Label { text: "Há alterações que ainda não foram salvas." }
}
