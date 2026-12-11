import QtCore
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: root
    width: 1500
    height: 860
    minimumWidth: 760
    minimumHeight: 560
    visible: true
    title: "Matriz"

    property var selectedIdea: ({})
    property bool sidebarShown: true
    // Barra escondida continua escondida na próxima abertura.
    Settings {
        category: "janela"
        property alias barraVisivel: root.sidebarShown
    }
    // "visao", "ideias" ou o id de uma empresa ou de um projeto
    property string page: "visao"
    readonly property var currentCompany: backend.companies.find(function(c) { return c.id === root.page }) || null

    readonly property var currentProject: backend.projects.find(function(p) { return p.id === root.page }) || null

    function projectsOf(companyId) {
        return backend.projects.filter(function(item) { return item.empresa === companyId })
    }

    function companyById(companyId) {
        return backend.companies.find(function(c) { return c.id === companyId }) || null
    }

    function projectFromIdea(ideaId) {
        return backend.projects.find(function(p) { return p.ideia_origem === ideaId }) || null
    }

    function projectStateTitle(key) {
        var found = backend.projectStates.find(function(s) { return s.chave === key })
        return found ? found.titulo : "Sem estado"
    }

    // Empresa do contexto atual, para pré-preencher ideias e projetos novos.
    function contextCompany() {
        if (currentCompany) return currentCompany.id
        return currentProject ? currentProject.empresa : ""
    }

    // Registro de projeto herda a empresa do projeto.
    function companyOfEntry(entry) {
        if (!entry.projeto) return entry.empresa
        var project = projectById(entry.projeto)
        return project ? project.empresa : ""
    }

    function entriesOf(kind, companyId, projectId) {
        return backend.entries.filter(function(e) {
            return e.status === kind && (projectId ? e.projeto === projectId
                                                   : root.companyOfEntry(e) === companyId)
        })
    }

    function entryById(entryId) {
        return backend.entries.find(function(e) { return e.id === entryId }) || null
    }

    function decisionStateTitle(key) {
        var found = backend.decisionStates.find(function(s) { return s.chave === key })
        return found ? found.titulo : "Sem estado"
    }

    function openEntry(kind, entry, companyId, projectId) {
        entryDialog.openFor(kind, entry, companyId, projectId)
    }

    // Pede confirmação e fecha a janela de origem só se a exclusão der certo.
    function confirmDelete(item, sourceDialog) {
        deleteDialog.item = item
        deleteDialog.source = sourceDialog
        deleteDialog.problem = ""
        deleteDialog.open()
    }

    function performDelete() {
        var item = deleteDialog.item
        var project = projectById(item.id)
        var parent = project && companyById(project.empresa) ? project.empresa : "visao"
        var wasOpen = page === item.id
        if (!backend.deleteRecord(item.id, item.hash)) {
            deleteDialog.problem = backend.notice
            return
        }
        if (wasOpen) page = parent
        if (deleteDialog.source === editorDialog) editorDialog.dirty = false
        if (deleteDialog.source) deleteDialog.source.close()  // a barra lateral não abre janela
        deleteDialog.close()
    }

    function moveIdea(idea, status) {
        if (idea && idea.status !== undefined && idea.status !== status)
            Qt.callLater(backend.saveIdea, idea.id, idea.titulo, idea.corpo, status, idea.hash)
    }

    function taskState(task) {
        // Estado desconhecido (editado à mão) aparece em "A fazer".
        return backend.taskStates.some(function(s) { return s.chave === task.estado }) ? task.estado : "a-fazer"
    }

    function projectById(projectId) {
        return backend.projects.find(function(p) { return p.id === projectId }) || null
    }

    function projectName(projectId) {
        var found = projectById(projectId)
        return found ? found.titulo : "Sem projeto"
    }

    function tasksOfProject(projectId) {
        return backend.tasks.filter(function(t) { return t.projeto === projectId })
    }

    function tasksOfCompany(companyId) {
        var ids = projectsOf(companyId).map(function(p) { return p.id })
        return backend.tasks.filter(function(t) { return ids.indexOf(t.projeto) >= 0 })
    }

    // Bloqueada enquanto algum pré-requisito existente não estiver concluído.
    function isBlocked(task) {
        return taskState(task) !== "concluida" && backend.tasks.some(function(other) {
            return task.bloqueada_por.indexOf(other.id) >= 0 && other.estado !== "concluida"
        })
    }

    function openTask(task, projectId) {
        taskDialog.openFor(task, projectId)
    }

    function taskSummary(tasks) {
        if (tasks.length === 0) return "Nenhuma"
        return backend.taskStates.map(function(state) {
            var count = tasks.filter(function(t) { return root.taskState(t) === state.chave }).length
            return count ? state.titulo + ": " + count : ""
        }).filter(function(line) { return line }).join("\n")
    }

    // Cor estável por empresa, derivada do identificador.
    function companyColor(companyId) {
        if (!companyId) return "transparent"
        var company = companyById(companyId)
        // Cor escrita à mão fora da lista é ignorada.
        if (company && backend.companyColors.indexOf(company.cor) >= 0) return Qt.lighter(company.cor, 1.0)
        var hue = parseInt(companyId.replace(/-/g, "").slice(0, 6), 16) % 360
        return Qt.hsla(hue / 360, 0.6, 0.55, 1)
    }

    function openResult(item) {
        if (item.tipo === "Empresa" || item.tipo === "Projeto") page = item.id
        else if (item.tipo === "Tarefa") openTask(item, "")
        else if (item.tipo === "Ideia") openEditor(item)
        else openEntry(item.status, item, "", "")
    }

    readonly property bool dialogOpen: editorDialog.visible || companyDialog.visible
        || projectDialog.visible || taskDialog.visible || entryDialog.visible
        || searchDialog.visible

    Shortcut {
        sequence: "Ctrl+K"
        enabled: backend.ready && !root.dialogOpen
        onActivated: searchDialog.start()
    }
    Shortcut { sequence: "Ctrl+\\"; onActivated: root.sidebarShown = !root.sidebarShown }
    Shortcut { sequence: "Ctrl+1"; enabled: !root.dialogOpen; onActivated: root.page = "visao" }
    Shortcut { sequence: "Ctrl+2"; enabled: !root.dialogOpen; onActivated: root.page = "ideias" }
    Shortcut { sequence: "Alt+Left"; enabled: !root.dialogOpen; onActivated: root.goBack() }

    function ideasOf(companyId) {
        return backend.ideas.filter(function(item) { return item.empresa === companyId })
    }

    function stateTitle(key) {
        var found = backend.companyStates.find(function(s) { return s.chave === key })
        return found ? found.titulo : "Sem estado"
    }

    // "AAAA-MM-DD" como data local; new Date(texto) leria em UTC e erraria o dia.
    function isoDate(text) {
        var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(text || "")
        if (!m) return null
        var date = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]))
        // 30 de fevereiro não pode virar 2 de março.
        return date.getMonth() === Number(m[2]) - 1 && date.getDate() === Number(m[3]) ? date : null
    }
    function daysLeft(task) {
        var due = isoDate(task.prazo)
        if (!due) return null
        var now = new Date()
        return Math.round((due - new Date(now.getFullYear(), now.getMonth(), now.getDate())) / 86400000)
    }
    function isOverdue(task) {
        var days = daysLeft(task)
        return days !== null && days < 0 && taskState(task) !== "concluida"
    }
    function dueLabel(task) {
        var days = daysLeft(task)
        if (days === null) return ""
        var date = Qt.formatDate(isoDate(task.prazo), "dd/MM")
        if (isOverdue(task)) return "atrasada desde " + date
        return days === 0 ? "vence hoje" : days === 1 ? "vence amanhã" : "vence " + date
    }
    function priorityLabel(task) {
        return { alta: "Prioridade alta", media: "Prioridade média", baixa: "Prioridade baixa" }[task.prioridade] || ""
    }
    // Atrasada, depois prioridade, depois o que já começou, depois o prazo mais próximo.
    function compareTasks(a, b) {
        var key = function(t) {
            var priority = { alta: 0, media: 1, baixa: 3 }[t.prioridade]
            return [isOverdue(t) ? 0 : 1, priority === undefined ? 2 : priority,
                    taskState(t) === "em-andamento" ? 0 : 1, daysLeft(t) === null ? 1e9 : daysLeft(t)]
        }
        var x = key(a), y = key(b)
        for (var i = 0; i < x.length; i++) if (x[i] !== y[i]) return x[i] - y[i]
        return 0
    }

    // Até três por projeto. A bloqueada fica logo abaixo de quem a bloqueia.
    function stepsFor(projects) {
        var groups = []
        projects.forEach(function(project) {
            if (root.isStopped(project)) return
            var open = root.tasksOfProject(project.id).filter(function(t) {
                var state = root.taskState(t)
                return state === "em-andamento" || state === "a-fazer"
            }).sort(root.compareTasks)
            var step = function(t, child) {
                return { projeto: project.titulo, tarefa: t, motivo: root.blockedBy(t), filha: child }
            }
            // As prontas ocupam as vagas primeiro; as bloqueadas usam o que sobrar.
            var ready = open.filter(function(t) { return !root.isBlocked(t) }).slice(0, 3)
            var waiting = open.filter(function(t) { return root.isBlocked(t) })
            var left = 3 - ready.length
            ready.forEach(function(parent) {
                var group = [step(parent, false)]
                waiting = waiting.filter(function(t) {
                    if (left <= 0 || t.bloqueada_por.indexOf(parent.id) < 0) return true
                    group.push(step(t, true))
                    left--
                    return false
                })
                groups.push(group)
            })
            waiting.slice(0, left).forEach(function(t) { groups.push([step(t, false)]) })
        })
        // Prontas antes das bloqueadas soltas; entre elas, a mais urgente primeiro.
        groups.sort(function(x, y) {
            var blocked = (x[0].motivo ? 1 : 0) - (y[0].motivo ? 1 : 0)
            return blocked || root.compareTasks(x[0].tarefa, y[0].tarefa)
        })
        return [].concat.apply([], groups)
    }

    function blockedBy(task) {
        if (!root.isBlocked(task)) return ""
        return "bloqueada por " + backend.tasks.filter(function(other) {
            return task.bloqueada_por.indexOf(other.id) >= 0 && other.estado !== "concluida"
        }).map(function(other) { return other.titulo }).join(", ")
    }

    // Concluir pode ser desfeito por alguns segundos.
    property var lastDone: null
    function completeTask(task) {
        var id = task.id, hash = task.hash, title = task.titulo, previous = taskState(task)
        // callLater: concluir recria a linha que foi clicada.
        Qt.callLater(function() {
            if (!backend.moveTask(id, "concluida", hash)) return
            root.lastDone = { id: id, titulo: title, estado: previous }
            undoTimer.restart()
        })
    }
    function undoComplete() {
        var done = lastDone
        lastDone = null
        var task = done ? backend.tasks.find(function(t) { return t.id === done.id }) : null
        // Se a tarefa já foi mexida depois, o estado antigo não passa por cima.
        if (task && task.estado === "concluida") backend.moveTask(task.id, done.estado, task.hash)
    }
    Timer { id: undoTimer; interval: 8000; onTriggered: root.lastDone = null }

    // Alt+Esquerda volta à tela anterior.
    property var history: []
    property string currentShown: "visao"
    property bool goingBack: false
    onPageChanged: {
        if (!goingBack && currentShown !== page) history = history.concat([currentShown]).slice(-30)
        currentShown = page
    }
    function goBack() {
        var past = history.slice()
        while (past.length) {
            var target = past.pop()
            // Telas excluídas desde a visita são puladas.
            if (target !== page && (target === "visao" || target === "ideias"
                    || companyById(target) || projectById(target))) {
                goingBack = true
                page = target
                goingBack = false
                break
            }
        }
        history = past
    }

    // Primeira tarefa pronta para começar.
    function nextTask(projectId) {
        return tasksOfProject(projectId).filter(function(t) {
            var state = root.taskState(t)
            return (state === "em-andamento" || state === "a-fazer") && !root.isBlocked(t)
        }).sort(compareTasks)[0] || null
    }

    function isStopped(project) {
        return ["pausado", "concluido", "cancelado"].indexOf(project.estado) >= 0
    }

    function editCompany(company) { companyDialog.openFor(company) }
    function editProject(project) { projectDialog.openFor(project, "") }
    function createCompany() { companyDialog.openFor(null) }
    function createProject(companyId) { projectDialog.openFor(null, companyId) }

    function openNewIdea(companyId, status) {
        openEditor(null)
        statusCombo.currentIndex = Math.max(0, backend.columns.findIndex(
            function(c) { return c.chave === status }))
        editorDialog.dirty = false
        Qt.callLater(function() { editorDialog.dirty = false })
        companyCombo.select(companyId)
    }

    // Ideia que virou empresa ou projeto sai do funil, mas o arquivo continua no lugar.
    property bool showPromoted: false
    readonly property var funnelIdeas: backend.ideas.filter(function(item) {
        return root.destinationOf(item.id) === null
    })

    function destinationOf(ideaId) {
        return companyFromIdea(ideaId) || projectFromIdea(ideaId)
    }

    function companyFromIdea(ideaId) {
        return backend.companies.find(function(c) { return c.ideia_origem === ideaId }) || null
    }

    function ideaById(ideaId) {
        return backend.ideas.find(function(i) { return i.id === ideaId }) || null
    }

    function ideasFor(status) {
        var source = showPromoted ? backend.ideas : funnelIdeas
        return source.filter(function(item) { return item.status === status })
    }

    function formatDate(value) {
        var date = new Date(value)
        if (isNaN(date.getTime())) return value
        return date.toLocaleDateString(Qt.locale("pt_BR"), Locale.ShortFormat)
    }

    function plural(n, one, many) { return n + " " + (n === 1 ? one : many) }

    function relativeDate(value) {
        var date = new Date(value)
        if (isNaN(date.getTime())) return value
        var day = function(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()) }
        var days = Math.round((day(new Date()) - day(date)) / 86400000)
        if (days === 0) return "hoje"
        if (days === 1) return "ontem"
        return days > 1 && days < 7 ? "há " + days + " dias" : "em " + formatDate(value)
    }

    // O checklist já aparece na barra de progresso; no resumo ele só polui.
    // Se não sobra texto antes dele, mostra tudo para não esconder a explicação.
    function cardSummary(text) {
        var full = (text || "").trim()
        return full.split(/[☐☑]/)[0].trim() || full
    }

    // Vazio = só linhas do modelo, em branco ou marcadores sem texto. Título do usuário conta.
    function isBlankBody(body, template) {
        var model = template.split("\n").map(function(line) { return line.trim() })
        return body.split("\n").every(function(line) {
            var text = line.trim()
            return /^(-(\s+\[ \])?)?$/.test(text) || model.indexOf(text) >= 0
        })
    }

    function recentItems(limit) {
        var kinds = { empresas: "Empresa", projetos: "Projeto", tarefas: "Tarefa",
                      diretorias: "Diretoria", decisoes: "Decisão", documentos: "Documento" }
        return backend.companies.concat(backend.projects, backend.tasks, backend.entries, backend.ideas)
            .sort(function(a, b) { return new Date(b.atualizada_em) - new Date(a.atualizada_em) })
            .slice(0, limit)
            .map(function(item) { return Object.assign({ tipo: kinds[item.status] || "Ideia" }, item) })
    }

    function openEditor(idea) {
        editorDialog.loading = true
        selectedIdea = idea || ({})
        editorTitle.text = idea && idea.id ? idea.titulo : ""
        editorBody.text = idea && idea.id ? idea.corpo : backend.initialBody
        statusCombo.currentIndex = idea && idea.id
            ? backend.columns.findIndex(function(c) { return c.chave === idea.status }) : 0
        companyCombo.select(idea && idea.id ? idea.empresa : "")
        editorBody.reset()
        editorHint.text = ""
        editorDialog.open()
        Qt.callLater(function() {
            editorDialog.dirty = false
            editorDialog.loading = false
            editorTitle.forceActiveFocus()
        })
    }

    function requestEditorClose() {
        if (editorDialog.dirty) discardDialog.open()
        else editorDialog.close()
    }

    onClosing: function(close) {
        if (editorDialog.visible && editorDialog.dirty) {
            close.accepted = false
            discardDialog.open()
        }
    }

    Shortcut {
        sequences: [StandardKey.New]
        enabled: backend.ready && !editorDialog.visible && !companyDialog.visible
                 && !projectDialog.visible && !taskDialog.visible && !entryDialog.visible && !trashDialog.visible
        onActivated: root.openNewIdea(root.contextCompany(), "entrada")
    }

    header: Controls.ToolBar {
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.largeSpacing
            anchors.rightMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing
            Controls.ToolButton {
                text: "☰"
                Accessible.name: "Mostrar ou esconder a barra lateral"
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.text: "Barra lateral (Ctrl+\\)"
                onClicked: root.sidebarShown = !root.sidebarShown
            }
            Controls.Label { text: "Matriz"; font.bold: true; font.pixelSize: 20 }
            Controls.Label { text: "v" + backend.version; font: Kirigami.Theme.smallFont; opacity: 0.6; visible: root.width >= 960 }
            Item { Layout.fillWidth: true }
            Controls.Label {
                text: "● " + backend.syncStatus
                Layout.rightMargin: Kirigami.Units.largeSpacing
                color: backend.syncStatus === "Sincronizado"
                       ? Kirigami.Theme.positiveTextColor
                       : (backend.syncStatus === "Conflito precisa de atenção"
                          || backend.syncStatus === "Erro dados locais salvos")
                         ? Kirigami.Theme.negativeTextColor
                         : Kirigami.Theme.neutralTextColor
            }
            Controls.Button {
                text: "Resolver conflitos (" + backend.conflicts.length + ")"
                visible: backend.conflicts.length > 0
                highlighted: true
                onClicked: conflictDialog.open()
            }
            Controls.Button {
                text: "Buscar  Ctrl+K"
                icon.name: "search"
                display: root.width >= 900 ? Controls.AbstractButton.TextBesideIcon
                                           : Controls.AbstractButton.IconOnly
                Layout.preferredWidth: root.width >= 1200 ? 260 : implicitWidth
                enabled: backend.ready
                onClicked: searchDialog.start()
            }
            Controls.Button {
                text: "Sincronizar"
                enabled: backend.ready && backend.githubEnabled && backend.syncStatus !== "Sincronizando"
                onClicked: backend.syncNow()
            }
            // A ação principal segue o contexto; as outras ficam na seta ao lado.
            Controls.Button {
                text: root.currentProject ? "Nova tarefa" : "Nova ideia"
                icon.name: "list-add"
                enabled: backend.ready
                highlighted: true
                Controls.ToolTip.visible: hovered && !root.currentProject
                Controls.ToolTip.text: "Ctrl+N"
                onClicked: {
                    if (root.currentProject) root.openTask(null, root.currentProject.id)
                    else root.openNewIdea(root.contextCompany(), "entrada")
                }
            }
            Controls.ToolButton {
                text: "▾"
                enabled: backend.ready
                Accessible.name: "Criar outro item"
                onClicked: newMenu.open()
                Controls.Menu {
                    id: newMenu
                    Controls.MenuItem {
                        text: "Nova ideia  (Ctrl+N)"
                        onTriggered: root.openNewIdea(root.contextCompany(), "entrada")
                    }
                    Controls.MenuItem { text: "Nova empresa"; onTriggered: companyDialog.openFor(null) }
                    Controls.MenuItem {
                        text: "Novo projeto"
                        onTriggered: projectDialog.openFor(null, root.contextCompany())
                    }
                }
            }
            Controls.ToolButton {
                text: "⋯"
                Accessible.name: "Mais opções"
                onClicked: moreMenu.open()
                Controls.Menu {
                    id: moreMenu
                    Controls.MenuItem {
                        text: "Recarregar"
                        enabled: backend.ready
                        onTriggered: backend.reload()
                    }
                    Controls.MenuItem { text: "Configurações"; onTriggered: settingsDialog.open() }
                }
            }
        }
    }

    Rectangle {
        visible: root.lastDone !== null
        z: 20
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Kirigami.Units.gridUnit
        width: Math.min(undoRow.implicitWidth + Kirigami.Units.gridUnit * 2, parent.width - 32)
        height: undoRow.implicitHeight + Kirigami.Units.largeSpacing
        radius: 8
        color: Kirigami.Theme.alternateBackgroundColor
        border.color: Kirigami.Theme.highlightColor
        RowLayout {
            id: undoRow
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.gridUnit
            anchors.rightMargin: Kirigami.Units.smallSpacing
            Controls.Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.lastDone ? "Concluída: " + root.lastDone.titulo : ""
            }
            Controls.Button { text: "Desfazer"; onClicked: root.undoComplete() }
        }
    }

    Sidebar {
        id: sidebar
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.sidebarShown ? Math.min(preferredWidth, root.width * 0.45) : 0
        visible: root.sidebarShown
        app: root
        onNewCompany: companyDialog.openFor(null)
        onShowDeleted: { trashProblem.text = ""; trashDialog.open() }
    }

    ColumnLayout {
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            id: breadcrumb
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            readonly property bool nested: root.currentCompany !== null || root.currentProject !== null
            readonly property var company: root.currentCompany
                || (root.currentProject ? root.companyById(root.currentProject.empresa) : null)
            Kirigami.Heading {
                visible: !breadcrumb.nested
                level: 1
                text: root.page === "ideias" ? "Incubadora" : "Início"
            }
            Controls.ToolButton {
                visible: breadcrumb.nested
                text: "Início"
                onClicked: root.page = "visao"
            }
            Controls.ToolButton {
                visible: breadcrumb.company !== null
                text: breadcrumb.company ? "› " + breadcrumb.company.titulo : ""
                onClicked: root.page = breadcrumb.company.id
            }
            Controls.Label {
                visible: root.currentProject !== null && breadcrumb.company === null
                text: "› Sem empresa"
            }
            Controls.ToolButton {
                visible: root.currentProject !== null
                text: root.currentProject ? "› " + root.currentProject.titulo : ""
            }
            Item { Layout.fillWidth: true }
            Controls.Button {
                visible: root.page !== "ideias" && root.page === "visao"
                text: "O que fazer agora"
                onClicked: root.prioritize()
            }
            Controls.Button {
                visible: root.page === "ideias"
                text: "Triagem com IA"
                onClicked: root.triage()
            }
            Controls.Button {
                visible: root.page === "visao" || root.page === "ideias"
                text: "Despejar e organizar"
                onClicked: root.dump()
            }
            Controls.CheckBox {
                readonly property int promoted: backend.ideas.length - root.funnelIdeas.length
                visible: root.page === "ideias" && (promoted > 0 || root.showPromoted)
                text: "Mostrar promovidas (" + promoted + ")"
                checked: root.showPromoted
                onToggled: root.showPromoted = checked
            }
        }

        // Confirmações somem sozinhas; erros ficam.
        Timer {
            id: noticeTimer
            property bool expired: false
            interval: 4000
            running: backend.noticeTransient
            onTriggered: expired = true
        }
        Connections {
            target: backend
            function onNoticeChanged() {
                noticeTimer.expired = false
                if (backend.noticeTransient) noticeTimer.restart()
                else noticeTimer.stop()
            }
        }

        Controls.Label {
            visible: backend.notice !== "" && !(backend.noticeTransient && noticeTimer.expired)
            Layout.fillWidth: true
            text: backend.notice
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.disabledTextColor
        }

        OverviewPage {
            visible: root.page === "visao"
            Layout.fillWidth: true
            Layout.fillHeight: true
            app: root
        }

        CompanyPage {
            visible: root.currentCompany !== null
            Layout.fillWidth: true
            Layout.fillHeight: true
            app: root
            onEditRequested: companyDialog.openFor(root.currentCompany)
            onNewProject: projectDialog.openFor(null, root.currentCompany.id)
        }

        ProjectPage {
            visible: root.currentProject !== null
            Layout.fillWidth: true
            Layout.fillHeight: true
            app: root
            onEditRequested: projectDialog.openFor(root.currentProject, "")
        }

        Controls.ScrollView {
            id: boardScroll
            implicitWidth: 0
            visible: root.page === "ideias"
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: board.width
            contentHeight: availableHeight
            clip: true

            Row {
                id: board
                height: boardScroll.availableHeight
                spacing: Kirigami.Units.largeSpacing
                width: Math.max(boardScroll.width, 5 * 210 + 4 * spacing)

                Repeater {
                    model: backend.columns
                    delegate: Kirigami.Card {
                        id: columnCard
                        required property var modelData
                        property var columnIdeas: root.ideasFor(modelData.chave)
                        width: (board.width - 4 * board.spacing) / 5
                        height: board.height

                        // Mostra onde o cartão vai cair.
                        Rectangle {
                            anchors.fill: parent
                            visible: columnDrop.containsDrag
                            color: "transparent"
                            radius: 6
                            border.width: 2
                            border.color: Kirigami.Theme.highlightColor
                        }

                        DropArea {
                            id: columnDrop
                            keys: ["ideia"]
                            anchors.fill: parent
                            onDropped: function(drop) {
                                root.moveIdea(drop.source.modelData, columnCard.modelData.chave)
                            }
                        }

                        contentItem: ColumnLayout {
                            spacing: Kirigami.Units.smallSpacing
                            RowLayout {
                                Layout.fillWidth: true
                                Controls.Label {
                                    text: columnCard.modelData.titulo
                                    font.bold: true
                                    font.pixelSize: 17
                                    Layout.fillWidth: true
                                }
                                Controls.Label {
                                    text: columnCard.columnIdeas.length
                                    horizontalAlignment: Text.AlignHCenter
                                    Layout.minimumWidth: 24
                                    color: Kirigami.Theme.disabledTextColor
                                }
                                Controls.ToolButton {
                                    text: "+"
                                    enabled: backend.ready
                                    Accessible.name: "Nova ideia em " + columnCard.modelData.titulo
                                    Controls.ToolTip.visible: hovered
                                    Controls.ToolTip.text: Accessible.name
                                    onClicked: root.openNewIdea("", columnCard.modelData.chave)
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                ListView {
                                    id: ideaList
                                    anchors.fill: parent
                                    clip: true
                                    spacing: Kirigami.Units.smallSpacing
                                    model: columnCard.columnIdeas
                                    // Com o mouse, arrastar move o cartão; a roda continua rolando.
                                    interactive: false
                                    boundsBehavior: Flickable.StopAtBounds
                                    Controls.ScrollBar.vertical: Controls.ScrollBar {}
                                    Controls.Label {
                                        anchors.centerIn: parent
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.WordWrap
                                        visible: ideaList.count === 0
                                        text: "Arraste uma ideia para cá ou use o +"
                                        color: Kirigami.Theme.disabledTextColor
                                    }
                                    delegate: Item {
                                        id: slot
                                        required property var modelData
                                        width: ideaList.width - Kirigami.Units.smallSpacing
                                        height: ideaCard.implicitHeight

                                        Kirigami.AbstractCard {
                                            id: ideaCard
                                            readonly property var modelData: slot.modelData
                                            width: slot.width
                                            HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                                            Rectangle {
                                                anchors.fill: parent
                                                visible: cardHover.hovered
                                                color: "transparent"
                                                radius: 6
                                                border.color: Kirigami.Theme.highlightColor
                                            }
                                            Drag.keys: ["ideia"]
                                            Drag.hotSpot.x: width / 2
                                            Drag.hotSpot.y: height / 2
                                            DragHandler {
                                                onActiveChanged: {
                                                    if (active) ideaCard.Drag.active = true
                                                    else ideaCard.Drag.drop()
                                                }
                                            }
                                            states: State {
                                                when: ideaCard.Drag.active
                                                ParentChange { target: ideaCard; parent: root.contentItem }
                                                PropertyChanges { ideaCard.z: 10 }
                                            }
                                            contentItem: ColumnLayout {
                                                spacing: Kirigami.Units.smallSpacing
                                                Rectangle {
                                                    readonly property var destination: root.destinationOf(modelData.id)
                                                    readonly property string companyId: destination
                                                        ? (destination.empresa || destination.id) : modelData.empresa
                                                    visible: companyId !== ""
                                                    Layout.fillWidth: true
                                                    implicitHeight: 3
                                                    color: root.companyColor(companyId)
                                                }
                                                Controls.Label {
                                                    text: modelData.titulo
                                                    font.bold: true
                                                    font.pixelSize: 15
                                                    Layout.fillWidth: true
                                                    wrapMode: Text.WordWrap
                                                }
                                                Controls.Label {
                                                    visible: text !== ""
                                                    text: root.cardSummary(modelData.resumo)
                                                    Layout.fillWidth: true
                                                    maximumLineCount: 3
                                                    elide: Text.ElideRight
                                                    wrapMode: Text.WordWrap
                                                    opacity: 0.82
                                                }
                                                Controls.Label {
                                                    readonly property var destination: root.destinationOf(modelData.id)
                                                    visible: destination !== null
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: destination ? "→ " + destination.titulo : ""
                                                    color: Kirigami.Theme.positiveTextColor
                                                }
                                                CardMeta {
                                                    Layout.fillWidth: true
                                                    progress: modelData.progresso
                                                }
                                                Controls.Label {
                                                    text: "Atualizada " + root.relativeDate(modelData.atualizada_em)
                                                    Layout.fillWidth: true
                                                    font.pixelSize: 11
                                                    color: Kirigami.Theme.disabledTextColor
                                                }
                                            }
                                            onClicked: root.openEditor(modelData)
                                        }
                                    }
                                }
                                WheelScroll { list: ideaList }
                            }
                        }
                    }
                }
            }
        }
    }

    Controls.Dialog {
        id: editorDialog
        property bool dirty: false
        property bool loading: false
        title: root.selectedIdea.id ? "Editar ideia" : "Nova ideia"
        modal: true
        closePolicy: Controls.Popup.NoAutoClose
        anchors.centerIn: parent
        width: Math.min(root.width - 32, Math.max(720, root.width * 0.78))
        height: Math.max(500, root.height * 0.78)

        contentItem: ColumnLayout {
            Keys.onEscapePressed: root.requestEditorClose()
            spacing: Kirigami.Units.smallSpacing
            Controls.TextField {
                id: editorTitle
                Layout.fillWidth: true
                placeholderText: "Título da ideia"
                font.pixelSize: 20
                font.bold: true
                onTextChanged: if (editorDialog.visible && !editorDialog.loading) editorDialog.dirty = true
            }
            MarkdownEditor {
                id: editorBody
                subject: editorTitle.text
                recordId: root.selectedIdea.id || ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                placeholderText: "Escreva em Markdown..."
                onTextChanged: if (editorDialog.visible && !editorDialog.loading) editorDialog.dirty = true

                Controls.Button {
                    id: promoteButton
                    readonly property bool existing: root.selectedIdea.id !== undefined
                    readonly property var company: existing ? root.companyFromIdea(root.selectedIdea.id) : null
                    readonly property var project: existing ? root.projectFromIdea(root.selectedIdea.id) : null
                    visible: existing
                    text: "Promover ▾"
                    onClicked: promoteMenu.open()

                    function leave(action) {
                        if (editorDialog.dirty) {
                            editorHint.text = "Salve a ideia antes de sair."
                            return
                        }
                        var idea = root.selectedIdea
                        editorDialog.close()
                        action(idea)
                    }

                    Controls.Menu {
                        id: promoteMenu
                        Controls.MenuItem {
                            text: promoteButton.company ? "Abrir empresa" : "Virar empresa"
                            onTriggered: {
                                var company = promoteButton.company
                                promoteButton.leave(function(idea) {
                                    if (company) root.page = company.id
                                    else companyDialog.openFromIdea(idea)
                                })
                            }
                        }
                        Controls.MenuItem {
                            text: promoteButton.project ? "Abrir projeto" : "Virar projeto de uma empresa"
                            onTriggered: {
                                var project = promoteButton.project
                                promoteButton.leave(function(idea) {
                                    if (project) root.page = project.id
                                    else projectDialog.openFromIdea(idea)
                                })
                            }
                        }
                    }
                }
                Controls.Label { text: "Empresa" }
                Controls.ComboBox {
                    id: companyCombo
                    Layout.preferredWidth: 180
                    model: [{ id: "", titulo: "Nenhuma" }].concat(backend.companies)
                    textRole: "titulo"
                    // Empresa ausente (arquivo removido) não apaga o vínculo ao salvar.
                    property string missing: ""
                    function select(companyId) {
                        var index = model.findIndex(function(c) { return c.id === companyId })
                        missing = index < 0 ? companyId : ""
                        currentIndex = Math.max(0, index)
                    }
                    function value() {
                        return currentIndex > 0 ? model[currentIndex].id : missing
                    }
                    onActivated: { missing = ""; editorDialog.dirty = true }
                }
                Controls.Label { text: "Coluna" }
                Controls.ComboBox {
                    id: statusCombo
                    Layout.preferredWidth: 180
                    model: backend.columns
                    textRole: "titulo"
                    onCurrentIndexChanged: if (editorDialog.visible && !editorDialog.loading) editorDialog.dirty = true
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Controls.Button {
                    text: "Excluir"
                    visible: root.selectedIdea.id !== undefined
                    onClicked: root.confirmDelete(root.selectedIdea, editorDialog)
                }
                Controls.Label {
                    id: editorHint
                    color: Kirigami.Theme.negativeTextColor
                }
                Controls.Label {
                    text: editorDialog.dirty ? "Alterações não salvas" : ""
                    color: Kirigami.Theme.neutralTextColor
                    Layout.fillWidth: true
                }
                Controls.Button { text: "Cancelar"; onClicked: root.requestEditorClose() }
                Controls.Button {
                    id: saveIdeaButton
                    text: "Salvar"
                    highlighted: true
                    Controls.ToolTip.visible: hovered
                    Controls.ToolTip.text: "Ctrl+S"
                    Shortcut {
                        sequences: [StandardKey.Save]
                        enabled: editorDialog.visible && !discardDialog.visible
                        onActivated: saveIdeaButton.clicked()
                    }
                    onClicked: {
                        var saved = false
                        if (root.selectedIdea.id) {
                            var newStatus = backend.columns[statusCombo.currentIndex].chave
                            saved = backend.saveIdea(root.selectedIdea.id, editorTitle.text,
                                                     editorBody.text, newStatus,
                                                     root.selectedIdea.hash, companyCombo.value())
                        } else {
                            saved = backend.createIdea(editorTitle.text, editorBody.text, companyCombo.value(),
                                                       backend.columns[statusCombo.currentIndex].chave)
                        }
                        if (saved) {
                            editorDialog.dirty = false
                            editorDialog.close()
                        }
                    }
                }
            }
        }
    }

    CompanyDialog {
        id: companyDialog
        onDeleteRequested: function(item) { root.confirmDelete(item, companyDialog) }
        anchors.centerIn: parent
        width: Math.min(1100, root.width - 48)
        height: Math.min(640, root.height - 48)
        onSaved: function(companyId) { root.page = companyId }
    }

    ProjectDialog {
        id: projectDialog
        onDeleteRequested: function(item) { root.confirmDelete(item, projectDialog) }
        anchors.centerIn: parent
        width: Math.min(1100, root.width - 48)
        height: Math.min(640, root.height - 48)
        onSaved: function(projectId) { root.page = projectId }
    }

    TaskDialog {
        id: taskDialog
        onDeleteRequested: function(item) { root.confirmDelete(item, taskDialog) }
        anchors.centerIn: parent
        width: Math.min(1100, root.width - 48)
        height: Math.min(720, root.height - 48)
    }

    EntryDialog {
        id: entryDialog
        onDeleteRequested: function(item) { root.confirmDelete(item, entryDialog) }
        anchors.centerIn: parent
        width: Math.min(1100, root.width - 48)
        height: Math.min(720, root.height - 48)
    }

    Controls.Dialog {
        id: deleteDialog
        property var item: null
        property var source: null
        property string problem: ""
        title: "Excluir?"
        modal: true
        anchors.centerIn: parent
        width: Math.min(520, root.width - 48)
        contentItem: ColumnLayout {
            Controls.Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: deleteDialog.item
                    ? "“" + deleteDialog.item.titulo + "” sairá do aplicativo. O histórico do Git guarda uma cópia."
                    : ""
            }
            Controls.Label {
                visible: deleteDialog.problem !== ""
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.negativeTextColor
                text: deleteDialog.problem
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                Controls.Button { text: "Cancelar"; onClicked: deleteDialog.close() }
                Controls.Button { text: "Excluir"; onClicked: root.performDelete() }
            }
        }
    }

    Controls.Dialog {
        id: trashDialog
        title: "Excluídos neste computador"
        modal: true
        anchors.centerIn: parent
        width: Math.min(680, root.width - 48)
        height: Math.min(560, root.height - 48)
        contentItem: ColumnLayout {
            Controls.Label {
                id: trashProblem
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                opacity: 0.8
            }
            ListView {
                id: trashList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: backend.deleted
                Controls.ScrollBar.vertical: Controls.ScrollBar {}
                Controls.Label {
                    anchors.centerIn: parent
                    visible: trashList.count === 0
                    text: "Nada excluído."
                    opacity: 0.7
                }
                delegate: RowLayout {
                    required property var modelData
                    width: trashList.width - Kirigami.Units.largeSpacing
                    Controls.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: modelData.tipo + ": " + modelData.titulo + "  —  " + modelData.quando
                    }
                    Controls.Button {
                        text: "Restaurar"
                        onClicked: {
                            var id = modelData.id
                            // callLater: restaurar recria a lista, inclusive este botão.
                            Qt.callLater(function() {
                                backend.restoreRecord(id)
                                trashProblem.text = backend.notice
                            })
                        }
                    }
                }
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                Controls.Button { text: "Fechar"; onClicked: trashDialog.close() }
            }
        }
    }

    function analyze(id) {
        var project = projectById(id)
        analysisDialog.start(project || companyById(id), project !== null)
    }
    AnalysisDialog { id: analysisDialog }

    function chat(id) {
        var project = projectById(id)
        chatDialog.start(project || companyById(id))
    }
    ChatDialog { id: chatDialog }
    BoardDialog { id: boardDialog }
    function boardAI(mode, projectId) { boardDialog.start(mode, projectById(projectId)) }
    function projectAI(kind, title, projectId) {
        overviewDialog.recordId = projectId
        overviewDialog.start(kind, title)
    }
    // Ação do cartão: a resposta é acrescentada à descrição da tarefa.
    AiDialog {
        id: taskDialogAI
        property var task: null
        onAppendRequested: function(text) {
            backend.assistant.appendToTask(task.id, text, task.hash)
        }
    }
    function taskAI(task, action) {
        taskDialogAI.task = task
        taskDialogAI.recordId = task.id
        taskDialogAI.subject = task.titulo
        taskDialogAI.body = task.corpo
        taskDialogAI.start(action.chave, action.titulo)
    }
    AiDialog { id: overviewDialog }
    DumpDialog { id: dumpDialog }
    function prioritize() { overviewDialog.start("prioridades", "O que fazer agora") }
    function triage() { overviewDialog.start("triagem", "Triagem da Incubadora") }
    function dump() { dumpDialog.start() }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: !root.dialogOpen; onActivated: root.dump() }

    SearchDialog {
        id: searchDialog
        recents: backend.ready ? root.recentItems(8) : []
        anchors.centerIn: parent
        width: Math.min(680, root.width - 48)
        height: Math.min(520, root.height - 48)
        onChosen: function(item) { root.openResult(item) }
    }

    Controls.Dialog {
        id: discardDialog
        title: "Descartar alterações?"
        modal: true
        anchors.centerIn: parent
        standardButtons: Controls.Dialog.Discard | Controls.Dialog.Cancel
        onDiscarded: {
            editorDialog.dirty = false
            editorDialog.close()
        }
        Controls.Label { text: "Há alterações que ainda não foram salvas." }
    }

    Controls.Dialog {
        id: conflictDialog
        title: "Resolver versões diferentes"
        modal: true
        anchors.centerIn: parent
        width: Math.min(900, root.width - 48)
        height: Math.min(720, root.height - 48)
        contentItem: ColumnLayout {
            Controls.Label {
                Layout.fillWidth: true
                text: "Nada é escolhido automaticamente. As cópias de recuperação permanecem guardadas."
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.disabledTextColor
            }
            Controls.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ListView {
                    id: conflictList
                    model: backend.conflicts
                    spacing: Kirigami.Units.largeSpacing
                    delegate: Kirigami.Card {
                        required property var modelData
                        width: conflictList.width - Kirigami.Units.smallSpacing
                        contentItem: ColumnLayout {
                            Controls.Label {
                                Layout.fillWidth: true
                                text: modelData.titulo_local + " ↔ " + modelData.titulo_remoto
                                font.bold: true
                                wrapMode: Text.WordWrap
                            }
                            Controls.Label {
                                Layout.fillWidth: true
                                text: "Local: " + (modelData.data_local || "excluída")
                                      + "  •  GitHub: " + (modelData.data_remota || "excluída")
                                color: Kirigami.Theme.disabledTextColor
                                wrapMode: Text.WordWrap
                            }
                            Controls.TextArea {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 150
                                text: modelData.diff || "Alteração de nome, coluna ou exclusão."
                                readOnly: true
                                selectByMouse: true
                                wrapMode: TextEdit.NoWrap
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.smallSpacing
                                Controls.Button {
                                    text: "Manter versão local"
                                    onClicked: backend.resolveConflict(modelData.conflito, modelData.id,
                                                                       "local", "", "", "entrada")
                                }
                                Controls.Button {
                                    text: "Manter versão GitHub"
                                    onClicked: backend.resolveConflict(modelData.conflito, modelData.id,
                                                                       "remote", "", "", "entrada")
                                }
                                Controls.Button {
                                    text: "Manter ambas"
                                    onClicked: backend.resolveConflict(modelData.conflito, modelData.id,
                                                                       "both", "", "", "entrada")
                                }
                                Controls.Button {
                                    text: "Editar versão combinada"
                                    onClicked: {
                                        var value = backend.conflictVersion(modelData.conflito, modelData.id, "local")
                                        if (!value.titulo)
                                            value = backend.conflictVersion(modelData.conflito, modelData.id, "remote")
                                        combinedDialog.conflictId = modelData.conflito
                                        combinedDialog.ideaId = modelData.id
                                        combinedTitle.text = value.titulo || ""
                                        combinedBody.text = value.corpo || ""
                                        combinedStatus.currentIndex = Math.max(0, backend.columns.findIndex(
                                            function(c) { return c.chave === value.status }))
                                        combinedDialog.open()
                                    }
                                }
                            }
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Controls.Button { text: "Fechar"; onClicked: conflictDialog.close() }
            }
        }
    }

    Controls.Dialog {
        id: combinedDialog
        property string conflictId: ""
        property string ideaId: ""
        title: "Editar versão combinada"
        modal: true
        anchors.centerIn: parent
        width: Math.min(760, root.width - 64)
        height: Math.min(620, root.height - 64)
        contentItem: ColumnLayout {
            Controls.TextField { id: combinedTitle; Layout.fillWidth: true; placeholderText: "Título" }
            Controls.ComboBox {
                id: combinedStatus
                Layout.fillWidth: true
                model: backend.columns
                textRole: "titulo"
            }
            Controls.TextArea {
                id: combinedBody
                Layout.fillWidth: true
                Layout.fillHeight: true
                wrapMode: TextEdit.Wrap
                placeholderText: "Conteúdo Markdown combinado"
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Controls.Button { text: "Cancelar"; onClicked: combinedDialog.close() }
                Controls.Button {
                    text: "Usar combinação"
                    highlighted: true
                    onClicked: {
                        if (backend.resolveConflict(combinedDialog.conflictId, combinedDialog.ideaId,
                                                    "combined", combinedTitle.text, combinedBody.text,
                                                    backend.columns[combinedStatus.currentIndex].chave))
                            combinedDialog.close()
                    }
                }
            }
        }
    }

    Controls.Dialog {
        id: settingsDialog
        title: "Configurações"
        modal: true
        anchors.centerIn: parent
        width: Math.min(680, root.width - 48)
        ColumnLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.largeSpacing
            Controls.Label { text: "Cofre de ideias"; font.bold: true; font.pixelSize: 18 }
            Controls.TextField {
                Layout.fillWidth: true
                text: backend.vaultPath
                readOnly: true
                selectByMouse: true
            }
            RowLayout {
                Controls.Button { text: "Copiar caminho"; onClicked: backend.copyVaultPath() }
                Controls.Button { text: "Abrir pasta"; onClicked: backend.openVault() }
            }
            Controls.Label { text: "Quantidade de ideias: " + backend.ideaCount }
            Controls.Label { text: backend.syncStatus; color: Kirigami.Theme.disabledTextColor }
            Controls.Label { text: backend.authStatus; color: Kirigami.Theme.disabledTextColor }
            Controls.Label { text: "GitHub"; font.bold: true; font.pixelSize: 18 }
            Controls.Label {
                Layout.fillWidth: true
                text: backend.githubEnabled
                      ? "A integração usa o login oficial do GitHub CLI."
                      : "Integração desativada somente neste aplicativo."
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.disabledTextColor
            }
            RowLayout {
                Controls.Button { text: "Conectar conta"; onClicked: backend.connectGithub() }
                Controls.Button { text: "Cancelar login"; onClicked: backend.cancelGithubLogin() }
                Controls.Button {
                    text: "Desconectar do aplicativo"
                    enabled: backend.githubEnabled
                    onClicked: backend.disconnectGithub()
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                text: "Desconectar não encerra o login global do GitHub CLI nem apaga o cofre local."
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.disabledTextColor
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Controls.Button { text: "Fechar"; onClicked: settingsDialog.close() }
            }
        }
    }
}
