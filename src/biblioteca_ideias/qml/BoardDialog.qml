import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Mudanças no quadro propostas pela IA. Só grava o que estiver marcado, ao clicar em Aplicar.
Controls.Dialog {
    id: dialog
    property var project: null
    property string mode
    property int request: 0
    property var report: null
    property var changes: []
    property string problem: ""
    readonly property bool busy: request > 0
    readonly property bool telling: mode === "atualizar"
    readonly property int marked: changes.filter(function(c) { return c.marcado }).length

    modal: true
    closePolicy: Controls.Popup.CloseOnEscape
    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(820, parent ? parent.width - 48 : 820)
    height: parent ? parent.height - 48 : 640

    function start(newMode, item) {
        mode = newMode
        project = item
        title = ({ atualizar: "Contar o que aconteceu", organizar: "Organizar o quadro",
                   revisar: "Revisar o quadro" })[mode] + ": " + item.titulo
        report = null
        changes = []
        problem = ""
        input.clear()
        open()
        if (telling) input.forceActiveFocus()
        else ask()
    }

    function ask() {
        problem = ""
        report = null
        changes = []
        request = backend.assistant.askBoard(mode, project.id, input.text)
        if (request === 0) problem = "Conte o que aconteceu."
    }

    function mark(index, value) {
        var next = changes.slice()
        next[index] = Object.assign({}, next[index], { marcado: value })
        changes = next
    }

    function apply() {
        var done = backend.assistant.applyBoard(project.id, changes)
        if (done.falhas.length === 0) { close(); return }
        changes = []
        report = null
        problem = done.feitas + " aplicadas. Não gravei (mudaram depois do pedido ou dependência inválida): "
                  + done.falhas.join(", ")
    }

    onClosed: if (busy) { backend.cancelAI(); request = 0 }

    Connections {
        target: backend
        function onAiFinished(number, ok, text) {
            if (number !== dialog.request) return
            dialog.request = 0
            if (!ok) { dialog.problem = text; return }
            var parsed = backend.assistant.parseBoard(text)
            if (!parsed.ok) { dialog.problem = "Não entendi a resposta. Tente de novo."; return }
            dialog.report = parsed
            dialog.changes = parsed.mudancas
        }
    }

    contentItem: ColumnLayout {
        Controls.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.6
            text: "O projeto e as tarefas dele são enviados à Anthropic pelo seu Claude."
        }
        Controls.ScrollView {
            visible: dialog.report === null
            Layout.fillWidth: true
            Layout.fillHeight: true
            Controls.TextArea {
                id: input
                enabled: !dialog.busy
                wrapMode: TextEdit.Wrap
                placeholderText: dialog.telling
                    ? "Ex.: terminei o logo, o fornecedor só responde sexta, preciso ver o preço."
                    : "Observações para a IA (opcional)"
            }
        }
        Controls.ScrollView {
            id: scroll
            visible: dialog.report !== null
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            ColumnLayout {
                width: scroll.availableWidth
                TextEdit {
                    visible: text !== ""
                    Layout.fillWidth: true
                    text: dialog.report ? backend.safePreviewMarkdown(dialog.report.observacoes) : ""
                    textFormat: TextEdit.MarkdownText
                    wrapMode: TextEdit.Wrap
                    readOnly: true
                    selectByMouse: true
                    color: Kirigami.Theme.textColor
                }
                Controls.Label {
                    visible: dialog.report !== null && dialog.changes.length === 0
                    text: "Nenhuma mudança proposta."
                    opacity: 0.7
                }
                Repeater {
                    // Pelo número: marcar um item não recria a lista inteira.
                    model: dialog.changes.length
                    delegate: RowLayout {
                        id: row
                        required property int index
                        readonly property var change: dialog.changes[index] || ({})
                        Controls.CheckBox {
                            Layout.alignment: Qt.AlignTop
                            checked: !!row.change.marcado
                            onToggled: dialog.mark(row.index, checked)
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Controls.Label {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                textFormat: Text.PlainText
                                font.bold: true
                                text: (row.change.nova ? "Nova: " : "") + (row.change.titulo || "")
                            }
                            Controls.Label {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                textFormat: Text.PlainText
                                text: row.change.resumo || ""
                            }
                            Controls.Label {
                                visible: text !== ""
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                textFormat: Text.PlainText
                                opacity: 0.6
                                text: row.change.motivo || ""
                            }
                        }
                    }
                }
            }
        }
        RowLayout {
            visible: dialog.busy
            Controls.BusyIndicator { running: dialog.busy }
            Controls.Label { text: "Olhando o quadro…" }
        }
        Controls.Label {
            visible: dialog.problem !== ""
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.negativeTextColor
            text: dialog.problem
        }
        RowLayout {
            Controls.Button {
                flat: true
                visible: dialog.report !== null
                text: "Voltar"
                onClicked: { dialog.report = null; dialog.changes = [] }
            }
            Item { Layout.fillWidth: true }
            Controls.Button { text: "Fechar"; onClicked: dialog.close() }
            Controls.Button {
                highlighted: true
                text: dialog.report === null ? "Propor mudanças"
                      : "Aplicar " + dialog.marked + (dialog.marked === 1 ? " mudança" : " mudanças")
                enabled: !dialog.busy && (dialog.report === null || dialog.marked > 0)
                onClicked: dialog.report === null ? dialog.ask() : dialog.apply()
            }
        }
    }
}
