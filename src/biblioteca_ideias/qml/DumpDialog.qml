import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Texto solto vira ideias, tarefas, decisões e documentos. Só cria o que estiver marcado.
Controls.Dialog {
    id: dialog
    property int request: 0
    property var items: []
    property var places: []
    property string problem: ""
    property int length: 0
    readonly property bool busy: request > 0
    readonly property int ready: items.filter(function(i) { return i.marcado && dialog.fits(i) }).length

    modal: true
    closePolicy: Controls.Popup.CloseOnEscape
    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(860, parent ? parent.width - 48 : 860)
    height: parent ? parent.height - 48 : 640
    title: "Despejar e organizar"

    function start() {
        problem = ""
        open()
        input.forceActiveFocus()
    }

    function ask() {
        problem = ""
        length = 0
        items = []
        places = backend.assistant.destinations()
        request = backend.assistant.askDump(input.text)
        if (request === 0) problem = "Escreva algo primeiro."
    }

    // Tarefa precisa de projeto; decisão e documento, de empresa ou projeto.
    function fits(item) {
        var place = places.find(function(p) { return p.id === item.destino })
        if (item.tipo === "tarefa") return !!place && place.projeto
        return item.tipo === "ideia" || (!!place && place.id !== "")
    }

    function change(index, key, value) {
        var next = items.slice()
        next[index] = Object.assign({}, next[index])
        next[index][key] = value
        items = next
    }

    function create() {
        var left = items.filter(function(item) {
            return !(item.marcado && dialog.fits(item)
                     && backend.assistant.createItem(item.tipo, item.titulo, item.texto, item.destino))
        })
        var made = items.length - left.length
        items = left
        if (left.length === 0 && made > 0) { input.clear(); close() }
    }

    onClosed: if (busy) { backend.cancelAI(); request = 0 }

    Connections {
        target: backend
        function onAiProgress(number, text) {
            if (number === dialog.request) dialog.length = text.length
        }
        function onAiFinished(number, ok, text) {
            if (number !== dialog.request) return
            dialog.request = 0
            if (!ok) { dialog.problem = text; return }
            dialog.items = backend.assistant.parseDump(text)
            if (dialog.items.length === 0) dialog.problem = "Não entendi a resposta. Tente de novo."
        }
    }

    contentItem: ColumnLayout {
        Controls.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.6
            text: "O texto e os nomes das suas empresas e projetos são enviados à Anthropic."
        }
        Controls.ScrollView {
            visible: dialog.items.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Controls.TextArea {
                id: input
                placeholderText: "Escreva ou cole tudo solto: ideias, afazeres, dúvidas, anotações de reunião…"
                wrapMode: TextEdit.Wrap
                enabled: !dialog.busy
            }
        }
        Controls.ScrollView {
            id: list
            visible: dialog.items.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            ColumnLayout {
                width: list.availableWidth
                Repeater {
                    // Pelo número: marcar um item não recria a lista inteira.
                    model: dialog.items.length
                    delegate: RowLayout {
                        id: row
                        required property int index
                        readonly property var item: dialog.items[index] || ({})
                        Controls.CheckBox {
                            checked: !!row.item.marcado
                            onToggled: dialog.change(row.index, "marcado", checked)
                        }
                        Controls.Label {
                            text: ({ ideia: "Ideia", tarefa: "Tarefa", decisao: "Decisão",
                                     documento: "Documento" })[row.item.tipo] || ""
                            Layout.preferredWidth: 90
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Controls.Label {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                textFormat: Text.PlainText
                                text: row.item.titulo || ""
                            }
                            Controls.Label {
                                visible: !!row.item.marcado && !dialog.fits(row.item)
                                color: Kirigami.Theme.neutralTextColor
                                text: row.item.tipo === "tarefa" ? "Escolha um projeto"
                                      : "Escolha uma empresa ou projeto"
                            }
                        }
                        Controls.ComboBox {
                            Layout.preferredWidth: 260
                            model: dialog.places
                            textRole: "titulo"
                            currentIndex: Math.max(0, dialog.places.findIndex(
                                function(p) { return p.id === row.item.destino }))
                            onActivated: function(choice) {
                                dialog.change(row.index, "destino", dialog.places[choice].id)
                            }
                        }
                    }
                }
            }
        }
        RowLayout {
            visible: dialog.busy
            Controls.BusyIndicator { running: dialog.busy }
            Controls.Label { text: "Organizando… " + (dialog.length ? dialog.length + " letras recebidas" : "") }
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
                visible: dialog.items.length > 0
                flat: true
                text: "Voltar ao texto"
                onClicked: dialog.items = []
            }
            Item { Layout.fillWidth: true }
            Controls.Button { text: "Fechar"; onClicked: dialog.close() }
            Controls.Button {
                highlighted: true
                text: dialog.items.length === 0 ? "Organizar"
                      : "Criar " + dialog.ready + (dialog.ready === 1 ? " item" : " itens")
                enabled: !dialog.busy && (dialog.items.length === 0 || dialog.ready > 0)
                onClicked: dialog.items.length === 0 ? dialog.ask() : dialog.create()
            }
        }
    }
}
