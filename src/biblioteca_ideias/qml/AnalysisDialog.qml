import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Análise completa de uma empresa ou projeto. Só grava ao clicar em aplicar ou criar.
Controls.Dialog {
    id: dialog
    property var record: null  // como estava quando a análise começou
    property bool isProject: false
    property int request: 0
    property string answer: ""
    property var report: null
    property var chosen: []
    property string problem: ""
    property bool applied: false
    property bool created: false
    property bool saved: false
    property string partial: ""
    readonly property bool busy: request > 0
    // Tarefa precisa de um projeto: na empresa, escolhe-se qual.
    readonly property var targets: !record ? [] : isProject ? [record]
        : backend.projects.filter(function(p) { return p.empresa === record.id })

    modal: true
    closePolicy: Controls.Popup.CloseOnEscape
    anchors.centerIn: parent
    width: parent ? Math.min(900, parent.width - 48) : 900
    height: parent ? parent.height - 48 : 640

    function start(item, project) {
        record = item
        isProject = project
        title = "Análise: " + item.titulo
        answer = ""
        applied = false
        notes.clear()
        open()
        ask("")
    }

    function ask(extra) {
        problem = ""
        partial = ""
        saved = false
        var previous = extra && answer ? "Sua análise anterior:\n" + answer + "\n\n" : ""
        report = null
        chosen = []
        created = false
        tabs.currentIndex = 0
        request = backend.analyze(record.id, previous + extra)
        if (request === 0) problem = "Registro não encontrado."
    }

    function apply() {
        var current = (isProject ? backend.projects : backend.companies)
            .find(function(item) { return item.id === record.id })
        var text = report.descricao + "\n"
        // O hash antigo impede passar por cima de uma edição feita nesse meio tempo.
        var saved = !current ? "" : isProject
            ? backend.saveProject(record.id, record.titulo, record.empresa, record.estado, text, record.hash, "")
            : backend.saveCompany(record.id, record.titulo, record.estado, text, record.hash)
        if (saved) applied = true
        else problem = "Não gravei: o registro mudou depois da análise. Analise de novo."
    }

    function create() {
        var project = targets[isProject ? 0 : projectPick.currentIndex]
        if (!project) return
        chosen.forEach(function(name) {
            backend.saveTask("", name, project.id, "a-fazer", backend.taskBody, "", [])
        })
        created = true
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
            dialog.answer = text
            dialog.report = backend.splitAnalysis(text)
            dialog.chosen = dialog.report.tarefas.slice()
        }
    }

    component Reading: Controls.ScrollView {
        id: view
        property alias text: shown.text
        default property alias extra: column.data
        contentWidth: availableWidth
        clip: true
        ColumnLayout {
            id: column
            width: view.availableWidth
            TextEdit {
                id: shown
                visible: text !== ""
                Layout.fillWidth: true
                textFormat: TextEdit.MarkdownText
                wrapMode: TextEdit.Wrap
                readOnly: true
                selectByMouse: true
                color: Kirigami.Theme.textColor
            }
        }
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        Controls.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.6
            text: "Descrição, ideia de origem, tarefas, decisões e documentos ligados são enviados à Anthropic pelo seu Claude."
        }
        RowLayout {
            visible: dialog.busy
            Controls.BusyIndicator { running: dialog.busy }
            Controls.Label { text: "Lendo tudo e analisando. Pode levar alguns minutos." }
        }
        Controls.Label {
            visible: dialog.problem !== ""
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.negativeTextColor
            text: dialog.problem
        }
        Controls.TabBar {
            id: tabs
            visible: dialog.report !== null
            Controls.TabButton { text: "Nova descrição"; width: implicitWidth }
            Controls.TabButton { text: "Diagnóstico"; width: implicitWidth }
            Controls.TabButton {
                text: "Tarefas (" + (dialog.report ? dialog.report.tarefas.length : 0) + ")"
                width: implicitWidth
            }
            Controls.TabButton { text: "Perguntas"; width: implicitWidth }
            Controls.TabButton { text: "Como está hoje"; width: implicitWidth }
        }
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: dialog.report !== null
            currentIndex: tabs.currentIndex
            Reading {
                text: dialog.report ? backend.safePreviewMarkdown(dialog.report.descricao) : ""
            }
            Reading { text: dialog.report ? backend.safePreviewMarkdown(dialog.report.diagnostico) : "" }
            Reading {
                Repeater {
                    model: dialog.report ? dialog.report.tarefas : []
                    delegate: Controls.CheckBox {
                        required property string modelData
                        Layout.fillWidth: true
                        text: modelData
                        checked: true
                        enabled: !dialog.created
                        onToggled: dialog.chosen = dialog.report.tarefas.filter(function(name) {
                            return name === modelData ? checked : dialog.chosen.indexOf(name) >= 0
                        })
                    }
                }
                RowLayout {
                    visible: !dialog.isProject && dialog.targets.length > 0
                    Controls.Label { text: "Criar no projeto" }
                    Controls.ComboBox {
                        id: projectPick
                        Layout.preferredWidth: 260
                        model: dialog.targets
                        textRole: "titulo"
                    }
                }
                Controls.Label {
                    visible: !dialog.isProject && dialog.targets.length === 0
                    text: "Crie um projeto nesta empresa para transformar em tarefas."
                    opacity: 0.7
                }
                Controls.Button {
                    highlighted: true
                    text: dialog.created ? "Tarefas criadas"
                        : "Criar " + (dialog.chosen.length === 1 ? "1 tarefa" : dialog.chosen.length + " tarefas")
                    enabled: !dialog.created && dialog.chosen.length > 0 && dialog.targets.length > 0
                    onClicked: dialog.create()
                }
            }
            Reading { text: dialog.report ? backend.safePreviewMarkdown(dialog.report.perguntas) : "" }
            Reading { text: dialog.record ? backend.safePreviewMarkdown(dialog.record.corpo) : "" }
        }
        Controls.ScrollView {
            id: live
            visible: dialog.report === null
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            TextEdit {
                width: live.availableWidth
                text: dialog.partial
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                readOnly: true
                color: Kirigami.Theme.textColor
            }
        }
        RowLayout {
            Controls.TextField {
                id: notes
                Layout.fillWidth: true
                placeholderText: "Responda às perguntas ou peça um ajuste (opcional)"
                enabled: !dialog.busy
                onAccepted: dialog.ask(text)
            }
            Controls.Button {
                text: "Analisar de novo"
                // Depois de aplicar, o registro mudou: a próxima análise parte dele.
                enabled: !dialog.busy && !dialog.applied
                onClicked: dialog.ask(notes.text)
            }
        }
        RowLayout {
            Controls.Button {
                flat: true
                text: dialog.saved ? "Guardada em Documentos" : "Guardar análise"
                enabled: !dialog.saved && dialog.report !== null
                onClicked: dialog.saved = backend.assistant.saveAnalysis(dialog.record.id, dialog.answer)
            }
            Item { Layout.fillWidth: true }
            Controls.Button { text: "Fechar"; onClicked: dialog.close() }
            Controls.Button {
                highlighted: true
                text: dialog.applied ? "Descrição aplicada" : "Substituir a descrição"
                enabled: !dialog.applied && dialog.report !== null && dialog.report.descricao !== ""
                onClicked: dialog.apply()
            }
        }
    }
}
