import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Perguntas sobre uma empresa ou projeto. A conversa fica só na memória, até fechar o app.
Controls.Dialog {
    id: dialog
    property var record: null
    property var histories: ({})
    property var messages: []
    property int request: 0
    property string partial: ""
    property string problem: ""
    readonly property bool busy: request > 0

    modal: true
    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(720, parent ? parent.width - 48 : 720)
    height: parent ? parent.height - 48 : 640

    function start(item) {
        record = item
        title = "Perguntar sobre " + item.titulo
        messages = histories[item.id] || []
        problem = ""
        open()
        question.forceActiveFocus()
    }

    function send() {
        var text = question.text.trim()
        if (!text || busy) return
        problem = ""
        partial = ""
        request = backend.assistant.askChat(record.id, messages, text)
        if (request === 0) { problem = "Registro não encontrado."; return }
        add("Você", text)
        question.clear()
    }

    function add(who, text) {
        messages = messages.concat([{ quem: who, texto: text }])
        histories[record.id] = messages
    }

    onClosed: if (busy) { backend.cancelAI(); request = 0 }

    Connections {
        target: backend
        function onAiProgress(number, text) {
            if (number === dialog.request) dialog.partial = text
        }
        function onAiFinished(number, ok, text) {
            if (number !== dialog.request) return
            dialog.request = 0
            if (ok) dialog.add("Claude", text)
            else dialog.problem = text
        }
    }

    contentItem: ColumnLayout {
        Controls.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.6
            text: "O que está ligado a este registro é enviado à Anthropic a cada pergunta."
        }
        Controls.ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            ColumnLayout {
                width: scroll.availableWidth
                spacing: Kirigami.Units.largeSpacing
                onImplicitHeightChanged: Qt.callLater(function() {
                    var view = scroll.contentItem
                    view.contentY = Math.max(0, view.contentHeight - view.height)
                })
                Repeater {
                    model: dialog.messages
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        Controls.Label { text: modelData.quem; font.bold: true }
                        TextEdit {
                            Layout.fillWidth: true
                            text: backend.safePreviewMarkdown(modelData.texto)
                            textFormat: TextEdit.MarkdownText
                            wrapMode: TextEdit.Wrap
                            readOnly: true
                            selectByMouse: true
                            color: Kirigami.Theme.textColor
                        }
                    }
                }
                Controls.Label {
                    visible: dialog.busy
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: dialog.partial || "O Claude está pensando…"
                }
            }
        }
        Controls.Label {
            visible: dialog.problem !== ""
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.negativeTextColor
            text: dialog.problem
        }
        RowLayout {
            Controls.TextField {
                id: question
                Layout.fillWidth: true
                placeholderText: "Ex.: o que falta para lançar?"
                onAccepted: dialog.send()
            }
            Controls.Button { text: "Enviar"; enabled: !dialog.busy; onClicked: dialog.send() }
        }
    }
}
