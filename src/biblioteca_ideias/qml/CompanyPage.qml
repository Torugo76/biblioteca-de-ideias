import QtCore
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: page
    required property var app
    readonly property var company: app.currentCompany
    // Pelo id: recarregar o cofre não pode fechar o que está aberto.
    readonly property string companyId: company ? company.id : ""
    readonly property var projects: company ? app.projectsOf(companyId) : []
    readonly property var ideas: company ? app.ideasOf(companyId) : []
    readonly property int openTasks: company ? app.tasksOfCompany(companyId).filter(function(t) {
        return page.app.taskState(t) !== "concluida"
    }).length : 0
    readonly property int pending: company ? app.entriesOf("decisoes", companyId, "").filter(function(e) {
        return e.estado === "pendente"
    }).length : 0
    readonly property var steps: app.stepsFor(projects)

    // Última alteração de cada registro ligado à empresa (não é um histórico de ações).
    readonly property var activity: company ? app.recentItems(1000).filter(function(item) {
        if (item.id === page.companyId) return false  // a própria empresa não é novidade
        if (item.tipo === "Projeto" || item.tipo === "Ideia") return item.empresa === page.companyId
        if (item.tipo === "Tarefa") {
            var project = page.app.projectById(item.projeto)
            return project !== null && project.empresa === page.companyId
        }
        return item.tipo !== "Empresa" && page.app.companyOfEntry(item) === page.companyId
    }).slice(0, 6) : []

    // Projeto parado não aparece em "Próximos passos", então não recebe tarefa rápida.
    readonly property var activeProjects: projects.filter(function(p) { return !page.app.isStopped(p) })

    function addTask() {
        var title = newTask.text.trim()
        var project = activeProjects[taskProject.currentIndex]
        if (!title || !project) return
        if (backend.saveTask("", title, project.id, "a-fazer", backend.taskBody, "", []))
            newTask.clear()
    }

    // O que ficou aberto em cada empresa é lembrado neste computador.
    Settings {
        id: remembered
        category: "empresa"
        property string abertas: "{}"
        property string tarefaProjeto: "{}"
    }
    // Último projeto escolhido na tarefa rápida, por empresa.
    function savedProjects() {
        try { return JSON.parse(remembered.tarefaProjeto) || {} } catch (error) { return {} }
    }
    function restoreProject() {
        taskProject.chosenId = savedProjects()[companyId] || ""
        taskProject.pickChosen()
    }
    function rememberProject(projectId) {
        var all = savedProjects()
        all[companyId] = projectId
        remembered.tarefaProjeto = JSON.stringify(all)
    }
    function sections() { return [about, records, linked, recent] }
    // Configuração editada à mão ou truncada não pode travar as seções.
    function savedSections() {
        try { return JSON.parse(remembered.abertas) || {} } catch (error) { return {} }
    }
    function restoreSections() {
        var saved = savedSections()[companyId] || []
        sections().forEach(function(section, i) { section.open = saved[i] === true })
    }
    function rememberSections() {
        var all = savedSections()
        all[companyId] = sections().map(function(section) { return section.open })
        remembered.abertas = JSON.stringify(all)
    }

    function firstLine(text) {
        var lines = (text || "").split("\n")
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].replace(/^\s*(>|-(\s+\[[ xX]\])?)\s*/, "").replace(/\*\*/g, "").trim()
            if (line && line.charAt(0) !== "#") return line
        }
        return ""
    }

    function aboutHint() {
        if (!company) return ""
        var idea = app.ideaById(company.ideia_origem)
        return firstLine(company.corpo) || (idea ? firstLine(idea.corpo) : "") || "ainda sem descrição"
    }

    function recordsHint() {
        var count = function(kind) { return page.app.entriesOf(kind, page.companyId, "").length }
        return app.plural(count("decisoes"), "decisão", "decisões")
               + (pending > 0 ? " (" + app.plural(pending, "pendente", "pendentes") + ")" : "")
               + " · " + app.plural(count("documentos"), "documento", "documentos")
               + " · " + app.plural(count("diretorias"), "diretoria", "diretorias")
    }

    signal editRequested()
    signal newProject()
    spacing: Kirigami.Units.largeSpacing

    onCompanyIdChanged: { restoreSections(); restoreProject(); newTask.clear() }
    Component.onCompleted: { restoreSections(); restoreProject() }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        Controls.AbstractButton {
            id: colorButton
            implicitWidth: 52
            implicitHeight: 52
            Accessible.name: "Escolher a cor da empresa"
            hoverEnabled: true
            Controls.ToolTip.visible: hovered
            Controls.ToolTip.text: "Escolher cor"
            onClicked: colorPopup.open()
            contentItem: Avatar {
                name: page.company ? page.company.titulo : ""
                tint: page.app.companyColor(page.companyId)
                border.width: colorButton.hovered || colorButton.visualFocus ? 3 : 1
            }
            Controls.Popup {
                id: colorPopup
                y: colorButton.height + Kirigami.Units.smallSpacing
                function pick(color) {
                    close()
                    Qt.callLater(backend.setCompanyColor, page.companyId, color, page.company.hash)
                }
                contentItem: RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Repeater {
                        model: backend.companyColors
                        delegate: Controls.AbstractButton {
                            id: swatch
                            required property string modelData
                            required property int index
                            implicitWidth: 28
                            implicitHeight: 28
                            Accessible.name: "Cor " + (index + 1)
                            onClicked: colorPopup.pick(modelData)
                            contentItem: Rectangle {
                                radius: width / 2
                                color: swatch.modelData
                                border.width: page.company && page.company.cor === swatch.modelData ? 3 : 0
                                border.color: Kirigami.Theme.textColor
                            }
                        }
                    }
                    Controls.Button { text: "Automática"; onClicked: colorPopup.pick("") }
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Kirigami.Heading {
                Layout.fillWidth: true
                level: 1
                wrapMode: Text.WordWrap
                text: page.company ? page.company.titulo : ""
            }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Controls.ToolButton {
                    id: phaseButton
                    text: page.company ? "Fase: " + page.app.stateTitle(page.company.estado) + " ▾" : ""
                    onClicked: phaseMenu.open()
                    Controls.Menu {
                        id: phaseMenu
                        y: phaseButton.height
                        Repeater {
                            model: backend.companyStates
                            delegate: Controls.MenuItem {
                                required property var modelData
                                text: modelData.titulo
                                enabled: !!page.company && page.company.estado !== modelData.chave
                                // callLater: salvar recria o menu.
                                onTriggered: Qt.callLater(backend.setCompanyState, page.companyId,
                                                          modelData.chave, page.company.hash)
                            }
                        }
                    }
                }
                Controls.Label {
                    opacity: 0.6
                    text: page.app.plural(page.projects.length, "projeto", "projetos") + " · "
                          + page.app.plural(page.openTasks, "tarefa aberta", "tarefas abertas")
                }
            }
        }
        Controls.Button {
            text: "Perguntar"
            onClicked: page.app.chat(page.companyId)
        }
        Controls.Button {
            text: "Analisar com IA"
            onClicked: page.app.analyze(page.companyId)
        }
        Controls.ToolButton {
            text: "Editar"
            icon.name: "document-edit"
            Accessible.name: "Editar empresa"
            onClicked: page.editRequested()
        }
    }

    Controls.ScrollView {
        id: scroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: availableWidth
        clip: true

        GridLayout {
            width: scroll.availableWidth
            columns: scroll.availableWidth >= 900 ? 2 : 1
            columnSpacing: Kirigami.Units.gridUnit * 2
            rowSpacing: Kirigami.Units.largeSpacing

            // O que se faz.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 3
                Layout.minimumWidth: 0
                spacing: Kirigami.Units.largeSpacing

                RowLayout {
                    Kirigami.Heading { level: 2; text: "Projetos" }
                    Controls.ToolButton {
                        text: "Novo projeto"
                        icon.name: "list-add"
                        onClicked: page.newProject()
                    }
                }
                Flow {
                    id: tiles
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing
                    readonly property int columns: Math.max(1, Math.min(3, Math.floor(width / 320)))
                    readonly property real cellWidth: (width - (columns - 1) * spacing) / columns
                    Repeater {
                        model: page.projects
                        delegate: ProjectTile {
                            required property var modelData
                            width: tiles.cellWidth
                            app: page.app
                            project: modelData
                        }
                    }
                }

                Kirigami.Heading { level: 2; visible: page.projects.length > 0; text: "Próximos passos" }
                RowLayout {
                    visible: page.activeProjects.length > 0
                    Layout.fillWidth: true
                    Controls.TextField {
                        id: newTask
                        Layout.fillWidth: true
                        placeholderText: "Nova tarefa e Enter"
                        onAccepted: page.addTask()
                    }
                    Controls.ComboBox {
                        id: taskProject
                        Layout.preferredWidth: 220
                        model: page.activeProjects
                        textRole: "titulo"
                        // A lista é recriada a cada recarga: mantém o projeto escolhido.
                        property string chosenId
                        function pickChosen() {
                            currentIndex = Math.max(0, model.findIndex(function(p) { return p.id === chosenId }))
                        }
                        onActivated: { chosenId = model[currentIndex].id; page.rememberProject(chosenId) }
                        onModelChanged: pickChosen()
                        Accessible.name: "Projeto da nova tarefa"
                    }
                }
                Repeater {
                    model: page.steps
                    delegate: StepRow {
                        required property var modelData
                        app: page.app
                        step: modelData
                        showProject: true
                    }
                }
                Controls.Label {
                    visible: page.projects.length > 0 && page.steps.length === 0
                    text: "Nenhuma tarefa aberta."
                    opacity: 0.6
                }
            }

            // O que se consulta.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 2
                Layout.minimumWidth: 0
                spacing: Kirigami.Units.smallSpacing

                Section {
                    id: about
                    title: "Sobre a empresa"
                    hint: page.aboutHint()
                    onToggled: page.rememberSections()
                    // Um modelo só com títulos parece tela quebrada.
                    Controls.Label {
                        id: emptyBody
                        readonly property bool shown: page.company !== null
                            && page.app.isBlankBody(page.company.corpo, backend.companyBody)
                        visible: shown
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        text: "Descrição ainda vazia."
                    }
                    Controls.Button {
                        visible: emptyBody.shown
                        text: "Preencher descrição"
                        onClicked: page.editRequested()
                    }
                    TextEdit {
                        visible: !emptyBody.shown
                        Layout.fillWidth: true
                        text: page.company ? backend.pageMarkdown(page.company.titulo, page.company.corpo) : ""
                        onLinkActivated: function(link) {
                            if (link.indexOf("marcar:") === 0)
                                // callLater: salvar recria os dados que este texto mostra.
                                Qt.callLater(backend.toggleCheck, page.company.id,
                                             Number(link.slice(7)), page.company.hash)
                        }
                        HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
                        textFormat: TextEdit.MarkdownText
                        wrapMode: TextEdit.Wrap
                        readOnly: true
                        selectByMouse: true
                        color: Kirigami.Theme.textColor
                    }
                    OriginSection {
                        Layout.fillWidth: true
                        app: page.app
                        record: page.company
                        showText: true
                    }
                }

                Section {
                    id: records
                    title: "Registros"
                    hint: page.recordsHint()
                    onToggled: page.rememberSections()
                    Repeater {
                        model: [{ kind: "decisoes", titulo: "Decisões", novo: "Nova decisão" },
                                { kind: "documentos", titulo: "Documentos", novo: "Novo documento" },
                                { kind: "diretorias", titulo: "Diretorias", novo: "Nova diretoria" }]
                        delegate: ColumnLayout {
                            id: group
                            required property var modelData
                            readonly property var items: page.company
                                ? page.app.entriesOf(modelData.kind, page.companyId, "") : []
                            Layout.fillWidth: true
                            spacing: 0
                            RowLayout {
                                Controls.Label { text: group.modelData.titulo + "  " + group.items.length; font.bold: true }
                                Controls.ToolButton {
                                    icon.name: "list-add"
                                    text: group.modelData.novo
                                    display: Controls.AbstractButton.IconOnly
                                    Controls.ToolTip.visible: hovered
                                    Controls.ToolTip.text: text
                                    onClicked: page.app.openEntry(group.modelData.kind, null, page.companyId, "")
                                }
                            }
                            Repeater {
                                model: group.items
                                delegate: Controls.ItemDelegate {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    text: modelData.titulo
                                          + (group.modelData.kind === "decisoes"
                                             ? "  —  " + page.app.decisionStateTitle(modelData.estado)
                                             : modelData.responsavel ? "  —  " + modelData.responsavel : "")
                                          + (modelData.projeto ? " · " + page.app.projectName(modelData.projeto) : "")
                                    onClicked: page.app.openEntry(group.modelData.kind, modelData, page.companyId, "")
                                }
                            }
                        }
                    }
                }

                Section {
                    id: linked
                    title: "Ideias ligadas"
                    hint: String(page.ideas.length)
                    onToggled: page.rememberSections()
                    Repeater {
                        model: page.ideas
                        delegate: Controls.ItemDelegate {
                            required property var modelData
                            Layout.fillWidth: true
                            text: modelData.titulo
                            onClicked: page.app.openEditor(modelData)
                        }
                    }
                    Controls.Button {
                        flat: true
                        text: "+ Nova ideia aqui"
                        onClicked: page.app.openNewIdea(page.companyId, "entrada")
                    }
                }

                Section {
                    id: recent
                    title: "Atividade recente"
                    hint: page.activity.length ? page.activity[0].titulo + " · "
                          + page.app.relativeDate(page.activity[0].atualizada_em) : ""
                    onToggled: page.rememberSections()
                    Repeater {
                        model: page.activity
                        delegate: Controls.ItemDelegate {
                            id: change
                            required property var modelData
                            Layout.fillWidth: true
                            text: modelData.titulo
                            onClicked: if (modelData.id !== page.companyId) page.app.openResult(modelData)
                            contentItem: RowLayout {
                                Controls.Label { Layout.fillWidth: true; text: change.text; elide: Text.ElideRight }
                                Controls.Label {
                                    text: change.modelData.tipo + " · "
                                          + page.app.relativeDate(change.modelData.atualizada_em)
                                    opacity: 0.6
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
