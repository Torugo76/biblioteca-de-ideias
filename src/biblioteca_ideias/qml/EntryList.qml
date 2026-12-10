import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Lista de diretorias, decisões ou documentos de uma empresa ou de um projeto.
Controls.ScrollView {
    id: list
    required property var app
    property string kind
    property string companyId
    property string projectId
    property string newLabel
    readonly property var items: companyId || projectId
        ? app.entriesOf(kind, companyId, projectId) : []
    contentWidth: availableWidth
    clip: true

    function detail(entry) {
        var parts = []
        if (kind === "decisoes") parts.push(app.decisionStateTitle(entry.estado))
        if (kind === "diretorias" && entry.responsavel) parts.push(entry.responsavel)
        if (!list.projectId && entry.projeto) parts.push(app.projectName(entry.projeto))
        return parts.length ? "  —  " + parts.join(" · ") : ""
    }

    ColumnLayout {
        width: list.availableWidth
        RowLayout {
            Layout.fillWidth: true
            Controls.Label {
                Layout.fillWidth: true
                text: list.items.length === 0 ? "Nada registrado ainda." : ""
                opacity: 0.7
            }
            Controls.Button {
                text: list.newLabel
                onClicked: list.app.openEntry(list.kind, null, list.companyId, list.projectId)
            }
        }
        Repeater {
            model: list.items
            delegate: Controls.ItemDelegate {
                required property var modelData
                Layout.fillWidth: true
                text: modelData.titulo + list.detail(modelData)
                onClicked: list.app.openEntry(list.kind, modelData, list.companyId, list.projectId)
            }
        }
    }
}
