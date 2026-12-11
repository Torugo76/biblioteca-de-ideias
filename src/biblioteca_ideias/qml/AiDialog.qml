import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Resposta do Claude. Nada é aplicado sem um clique em "Substituir", "Acrescentar" ou "Criar".
Controls.Dialog {
    id: dialog
    property string kind
    property string recordId
    property string subject
    property string body
    property string about        // contexto que o registro ainda não guarda, como a empresa escolhida
    property bool canPlan: false // quem abriu sabe criar as tarefas sugeridas
    property int request: 0
    property string answer: ""
    property string questions: ""
    property string problem: ""
    property var tasks: []
    property var chosen: []
    property string partial: ""
    readonly property bool wholeApp: kind === "prioridades" || kind === "triagem"
    readonly property bool projectWide: kind === "comecar" || kind === "semana" || kind === "decisoes"
    readonly property bool overview: wholeApp || projectWide  // só leitura
    readonly property bool busy: request > 0
    readonly property bool listing: kind === "tarefas"
    readonly property bool complete: kind === "completo"
    readonly property bool replaces: kind === "escrita" || kind === "preencher" || complete
    signal replaceRequested(string text)
    signal appendRequested(string text)
    signal tasksChosen(var titles)

    modal: true
    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(720, parent ? parent.width - 48 : 720)
    height: Math.min(600, parent ? parent.height - 48 : 600)

    function start(newKind, newTitle) {
        kind = newKind
        title = newTitle
        answer = ""
        questions = ""
        tasks = []
        notes.clear()
        open()
        ask("")
    }

    function ask(extra) {
        problem = ""
        partial = ""
        var previous = extra && answer ? "Sua resposta anterior:\n" + answer + "\n\n" : ""
        var background = about ? about + "\n\n" : ""
        request = wholeApp ? backend.assistant.askOverview(kind, previous + extra)
            : projectWide ? backend.assistant.askProject(kind, recordId, previous + extra)
            : backend.askAI(kind, recordId, subject, body, background + previous + extra)
        if (request === 0) problem = "Escreva algo antes de pedir ajuda."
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
            if (!ok) { dialog.problem = text; return }
            if (dialog.listing) {
                dialog.tasks = backend.suggestedTasks(text)
                dialog.chosen = dialog.tasks.slice()
                dialog.answer = text
                if (dialog.tasks.length === 0) dialog.problem = "Não vieram tarefas. Tente de novo."
            } else if (dialog.complete) {
                var full = backend.splitAnalysis(text)
                dialog.answer = full.descricao
                dialog.questions = full.perguntas
                dialog.tasks = dialog.canPlan ? full.tarefas : []
                dialog.chosen = dialog.tasks.slice()
            } else {
                var parts = backend.splitAnswer(text)
                dialog.answer = parts[0]
                dialog.questions = parts[1]
            }
        }
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        Controls.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.6
            text: dialog.wholeApp ? "Um resumo das suas empresas, projetos e ideias é enviado à Anthropic."
                  : "Este texto e o que está ligado a ele são enviados à Anthropic pelo seu Claude."
        }
        RowLayout {
            visible: dialog.busy
            Controls.BusyIndicator { running: dialog.busy }
            Controls.Label { text: "O Claude está escrevendo…" }
        }
        Controls.Label {
            visible: dialog.problem !== ""
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.negativeTextColor
            text: dialog.problem
        }
        Controls.ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            ColumnLayout {
                width: scroll.availableWidth
                TextEdit {
                    visible: text !== ""
                    Layout.fillWidth: true
                    text: dialog.busy ? dialog.partial : dialog.listing ? ""
                          : dialog.overview ? backend.safePreviewMarkdown(dialog.answer) : dialog.answer
                    textFormat: dialog.overview && !dialog.busy ? TextEdit.MarkdownText : TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    readOnly: true
                    selectByMouse: true
                    color: Kirigami.Theme.textColor
                }
                Controls.Label {
                    visible: dialog.complete && dialog.tasks.length > 0
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    font.bold: true
                    text: "Tarefas sugeridas, criadas ao salvar:"
                }
                Repeater {
                    model: dialog.tasks
                    delegate: Controls.CheckBox {
                        required property string modelData
                        Layout.fillWidth: true
                        text: modelData
                        checked: true
                        onToggled: dialog.chosen = dialog.tasks.filter(function(title) {
                            return title === modelData ? checked : dialog.chosen.indexOf(title) >= 0
                        })
                    }
                }
                Controls.Label {
                    visible: dialog.questions !== ""
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    font.bold: true
                    text: "Perguntas para completar:\n" + dialog.questions
                }
            }
        }
        RowLayout {
            Controls.TextField {
                id: notes
                Layout.fillWidth: true
                placeholderText: "Responda ou peça um ajuste (opcional)"
                enabled: !dialog.busy
                onAccepted: dialog.ask(text)
            }
            Controls.Button {
                text: "Pedir de novo"
                enabled: !dialog.busy
                onClicked: dialog.ask(notes.text)
            }
        }
        RowLayout {
            Controls.Button {
                visible: !dialog.listing
                flat: true
                text: "Copiar resposta"
                enabled: dialog.answer !== ""
                onClicked: { copier.text = dialog.answer; copier.selectAll(); copier.copy() }
            }
            TextEdit { id: copier; visible: false }
            Item { Layout.fillWidth: true }
            Controls.Button { text: "Fechar"; onClicked: dialog.close() }
            Controls.Button {
                visible: !dialog.listing && !dialog.overview
                highlighted: true
                text: dialog.replaces ? "Substituir o texto" : "Acrescentar ao final"
                enabled: !dialog.busy && dialog.answer !== ""
                onClicked: {
                    if (dialog.replaces) dialog.replaceRequested(dialog.answer)
                    else dialog.appendRequested(dialog.answer)
                    if (dialog.complete && dialog.canPlan) dialog.tasksChosen(dialog.chosen)
                    dialog.close()
                }
            }
            Controls.Button {
                visible: dialog.listing
                highlighted: true
                text: "Criar " + (dialog.chosen.length === 1 ? "1 tarefa" : dialog.chosen.length + " tarefas")
                enabled: !dialog.busy && dialog.tasks.length > 0 && dialog.chosen.length > 0
                onClicked: { dialog.tasksChosen(dialog.chosen); dialog.close() }
            }
        }
    }
}
