import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Dados do registro ao lado do texto. Cada linha: { rotulo, valor, abrir }.
ColumnLayout {
    id: panel
    property var rows: []
    spacing: Kirigami.Units.largeSpacing

    Repeater {
        model: panel.rows
        delegate: ColumnLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: 0
            Controls.Label { text: modelData.rotulo; opacity: 0.6 }
            Controls.Label {
                visible: !modelData.abrir
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: modelData.valor
            }
            Controls.Button {
                visible: !!modelData.abrir
                Layout.fillWidth: true
                text: modelData.valor
                onClicked: modelData.abrir()
            }
        }
    }
}
