import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.Dialog {
    id: dialog
    property var results: []
    signal chosen(var item)
    modal: true
    title: "Buscar"

    // Sem texto, oferece o que mudou por último.
    property var recents: []

    function start() {
        field.text = ""
        results = recents
        list.currentIndex = 0
        open()
        field.forceActiveFocus()
    }

    function choose(index) {
        var item = results[index]
        if (!item) return
        close()
        chosen(item)
    }

    contentItem: ColumnLayout {
        Controls.TextField {
            id: field
            Layout.fillWidth: true
            placeholderText: "Ideia, empresa, projeto, tarefa, documento…"
            onTextChanged: {
                dialog.results = text.trim() ? backend.search(text) : dialog.recents
                list.currentIndex = 0
            }
            Keys.onDownPressed: list.incrementCurrentIndex()
            Keys.onUpPressed: list.decrementCurrentIndex()
            onAccepted: dialog.choose(list.currentIndex)
        }
        Controls.Label { visible: field.text.trim() === "" && list.count > 0; text: "Recentes"; opacity: 0.6 }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: dialog.results
            highlightMoveDuration: 0
            Controls.ScrollBar.vertical: Controls.ScrollBar {}
            Controls.Label {
                anchors.centerIn: parent
                visible: list.count === 0 && field.text !== ""
                text: "Nada encontrado."
                opacity: 0.7
            }
            delegate: Controls.ItemDelegate {
                required property var modelData
                required property int index
                width: list.width
                highlighted: ListView.isCurrentItem
                id: result
                text: modelData.titulo
                onClicked: dialog.choose(index)
                contentItem: RowLayout {
                    Controls.Label { Layout.fillWidth: true; text: result.text; elide: Text.ElideRight }
                    Controls.Label { text: result.modelData.tipo; opacity: 0.6 }
                }
            }
        }
    }
}
