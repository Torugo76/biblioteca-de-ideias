import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.Dialog {
    id: dialog
    signal deleteRequested(var item)
    property var project: null
    property string sourceIdea: ""
    property string problem: ""
    signal saved(string projectId)

    modal: true
    closePolicy: Controls.Popup.NoAutoClose
    title: project ? "Editar projeto" : sourceIdea ? "Promover ideia a projeto" : "Novo projeto"

    // Empresa que sumiu da pasta continua vinculada até o usuário escolher outra.
    property string missingCompany: ""
    // Escolha guardada pelo id: criar uma empresa recria a lista.
    property string chosenCompany: ""
    // Tarefas sugeridas pela IA; só existem depois de salvar o projeto.
    property var plannedTasks: []
    readonly property var company: backend.companies.find(
        function(c) { return c.id === dialog.chosenCompany }) || null

    // A empresa já salva vai no contexto; só uma escolha diferente precisa ser dita.
    function aboutCompany() {
        if (!company) return ""
        var saved = project || backend.ideas.find(function(i) { return i.id === dialog.sourceIdea })
        var before = saved ? saved.empresa : ""
        if (before === company.id) return ""
        return (before ? "A empresa passou a ser outra: ignore a empresa anterior do contexto.\n" : "")
               + "Empresa escolhida: " + company.titulo + "\n" + company.corpo
    }

    function pickCompany(companyId) {
        chosenCompany = companyId
        missingCompany = ""
        companyCombo.pick()
    }

    function fill(name, companyId, state, body) {
        problem = ""
        bodyField.reset()
        nameField.text = name
        bodyField.text = body
        var index = companyCombo.model.findIndex(function(c) { return c.id === companyId })
        missingCompany = index < 0 ? companyId : ""
        chosenCompany = index < 0 ? "" : companyId
        companyCombo.currentIndex = Math.max(0, index)
        plannedTasks = []
        stateCombo.currentIndex = Math.max(0, backend.projectStates.findIndex(
            function(s) { return s.chave === state }))
        open()
        original = snapshot()
        nameField.forceActiveFocus()
    }

    function openFor(item, companyId) {
        project = item
        sourceIdea = ""
        fill(item ? item.titulo : "", item ? item.empresa : companyId,
             item ? item.estado : "", item ? item.corpo : backend.projectBody)
    }

    function openFromIdea(idea) {
        project = null
        sourceIdea = idea.id
        // O texto completo continua só na ideia; aqui entra apenas o resumo.
        fill(idea.titulo, idea.empresa, "",
             backend.projectBody.replace("## Objetivo\n\n", "## Objetivo\n\n" + idea.resumo + "\n"))
    }

    // Esc e Cancelar só descartam texto depois de confirmar.
    property string original
    function snapshot() {
        return JSON.stringify([nameField.text, companyCombo.currentIndex, stateCombo.currentIndex, bodyField.text, plannedTasks])
    }
    function requestClose() {
        if (snapshot() === original) close()
        else discard.open()
    }
    DiscardDialog {
        id: discard
        onDiscarded: { close(); dialog.close() }
    }

    // Só o nome: o resto se preenche depois na página da empresa.
    Controls.Dialog {
        id: newCompany
        property string problem: ""
        function start() {
            companyName.clear()
            problem = ""
            open()
            companyName.forceActiveFocus()
        }
        function create() {
            var id = backend.saveCompany("", companyName.text, backend.companyStates[0].chave,
                                         backend.companyBody, "")
            if (id === "") { problem = backend.notice; return }
            dialog.pickCompany(id)
            close()
        }
        modal: true
        title: "Nova empresa"
        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(420, parent ? parent.width - 48 : 420)
        contentItem: ColumnLayout {
            Controls.TextField {
                id: companyName
                Layout.fillWidth: true
                placeholderText: "Nome da empresa"
                onAccepted: newCompany.create()
            }
            Controls.Label {
                visible: newCompany.problem !== ""
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.negativeTextColor
                text: newCompany.problem
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                Controls.Button { text: "Cancelar"; onClicked: newCompany.close() }
                Controls.Button { text: "Criar"; highlighted: true; onClicked: newCompany.create() }
            }
        }
    }

    contentItem: ColumnLayout {
        Keys.onEscapePressed: dialog.requestClose()
        spacing: Kirigami.Units.smallSpacing
        Controls.TextField { id: nameField; Layout.fillWidth: true; placeholderText: "Nome do projeto" }
        RowLayout {
            Controls.Label { text: "Empresa" }
            Controls.ComboBox {
                id: companyCombo
                Layout.preferredWidth: 220
                model: [{ id: "", titulo: "Escolha…" }].concat(backend.companies)
                textRole: "titulo"
                function pick() {
                    currentIndex = Math.max(0, model.findIndex(
                        function(c) { return c.id === dialog.chosenCompany }))
                }
                onModelChanged: pick()
                onActivated: { dialog.missingCompany = ""; dialog.chosenCompany = model[currentIndex].id }
            }
            Controls.ToolButton {
                text: "Nova empresa"
                icon.name: "list-add"
                onClicked: newCompany.start()
            }
            Controls.Label { text: "Estado" }
            Controls.ComboBox {
                id: stateCombo
                Layout.preferredWidth: 180
                model: backend.projectStates
                textRole: "titulo"
            }
        }
        MarkdownEditor {
            id: bodyField
            subject: nameField.text
            recordId: dialog.project ? dialog.project.id : dialog.sourceIdea
            canFill: true
            canPlan: true
            about: dialog.aboutCompany()
            onTasksPlanned: function(titles) { dialog.plannedTasks = titles.slice() }
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
        RowLayout {
            visible: dialog.plannedTasks.length > 0
            Controls.Label {
                text: dialog.plannedTasks.length === 1 ? "1 tarefa será criada ao salvar."
                      : dialog.plannedTasks.length + " tarefas serão criadas ao salvar."
            }
            Controls.ToolButton { text: "Não criar"; onClicked: dialog.plannedTasks = [] }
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
                text: "Excluir"
                visible: dialog.project !== null
                onClicked: dialog.deleteRequested(dialog.project)
            }
            Item { Layout.fillWidth: true }
            Controls.Button { text: "Cancelar"; onClicked: dialog.requestClose() }
            Controls.Button {
                id: saveButton
                text: "Salvar"
                highlighted: true
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.text: "Ctrl+S"
                Shortcut {
                    sequences: [StandardKey.Save]
                    enabled: dialog.visible && !newCompany.visible
                    onActivated: saveButton.clicked()
                }
                onClicked: {
                    var companyId = companyCombo.currentIndex > 0
                        ? companyCombo.model[companyCombo.currentIndex].id : dialog.missingCompany
                    var id = backend.saveProject(
                        dialog.project ? dialog.project.id : "", nameField.text, companyId,
                        backend.projectStates[stateCombo.currentIndex].chave, bodyField.text,
                        dialog.project ? dialog.project.hash : "", dialog.sourceIdea)
                    if (id === "") {
                        dialog.problem = backend.notice
                    } else {
                        dialog.plannedTasks.forEach(function(title) {
                            backend.saveTask("", title, id, "a-fazer", backend.taskBody, "", [])
                        })
                        dialog.close()
                        dialog.saved(id)
                    }
                }
            }
        }
    }
}
