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
    title: "Biblioteca de Ideias"

    property var selectedIdea: ({})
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
        deleteDialog.source.close()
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

    function ideasOf(companyId) {
        return backend.ideas.filter(function(item) { return item.empresa === companyId })
    }

    function stateTitle(key) {
        var found = backend.companyStates.find(function(s) { return s.chave === key })
        return found ? found.titulo : "Sem estado"
    }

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
            Controls.Label { text: "Biblioteca de Ideias"; font.bold: true; font.pixelSize: 20 }
            Controls.Label { text: "v" + backend.version; opacity: 0.6; visible: root.width >= 960 }
            Item { Layout.fillWidth: true }
            Controls.Label {
                text: backend.syncStatus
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
                text: "Sincronizar"
                enabled: backend.ready && backend.githubEnabled && backend.syncStatus !== "Sincronizando"
                onClicked: backend.syncNow()
            }
            Controls.Button {
                text: "Novo ▾"
                enabled: backend.ready
                highlighted: true
                onClicked: newMenu.open()
                Controls.Menu {
                    id: newMenu
                    Controls.MenuItem {
                        text: "Ideia  (Ctrl+N)"
                        onTriggered: root.openNewIdea(root.contextCompany(), "entrada")
                    }
                    Controls.MenuItem { text: "Empresa"; onTriggered: companyDialog.openFor(null) }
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

    Sidebar {
        id: sidebar
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 270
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

        Row {
            id: breadcrumb
            readonly property var company: root.currentCompany
                || (root.currentProject ? root.companyById(root.currentProject.empresa) : null)
            Controls.ToolButton { text: "Holding"; onClicked: root.page = "visao" }
            Controls.ToolButton {
                visible: breadcrumb.company !== null
                text: breadcrumb.company ? "› " + breadcrumb.company.titulo : ""
                onClicked: root.page = breadcrumb.company.id
            }
            Controls.ToolButton {
                visible: breadcrumb.company === null
                text: "› " + (root.page === "ideias" ? "Ideias"
                              : root.currentProject ? "Sem empresa" : "Visão geral")
            }
            Controls.ToolButton {
                visible: root.currentProject !== null
                text: root.currentProject ? "› " + root.currentProject.titulo : ""
            }
            Controls.CheckBox {
                visible: root.page === "ideias"
                text: "Mostrar promovidas (" + (backend.ideas.length - root.funnelIdeas.length) + ")"
                checked: root.showPromoted
                onToggled: root.showPromoted = checked
            }
        }

        Controls.Label {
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
                width: Math.max(boardScroll.availableWidth, 5 * 210 + 4 * spacing)

                Repeater {
                    model: backend.columns
                    delegate: Kirigami.Card {
                        id: columnCard
                        required property var modelData
                        property var columnIdeas: root.ideasFor(modelData.chave)
                        width: (board.width - 4 * board.spacing) / 5
                        height: board.height

                        DropArea {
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

                            ListView {
                                id: ideaList
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: Kirigami.Units.smallSpacing
                                model: columnCard.columnIdeas
                                // Com o mouse, arrastar move o cartão; a roda continua rolando.
                                interactive: false
                                boundsBehavior: Flickable.StopAtBounds
                                Controls.ScrollBar.vertical: Controls.ScrollBar {}
                                WheelHandler {
                                    target: null
                                    onWheel: function(event) {
                                        var limit = Math.max(0, ideaList.contentHeight - ideaList.height)
                                        ideaList.contentY = Math.max(0, Math.min(
                                            limit, ideaList.contentY - event.angleDelta.y / 2))
                                    }
                                }
                                Controls.Label {
                                    anchors.centerIn: parent
                                    visible: ideaList.count === 0
                                    text: "Nenhuma ideia"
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
                                            Controls.Label {
                                                text: modelData.titulo
                                                font.bold: true
                                                font.pixelSize: 15
                                                Layout.fillWidth: true
                                                wrapMode: Text.WordWrap
                                            }
                                            Controls.Label {
                                                text: modelData.resumo || "Sem resumo"
                                                Layout.fillWidth: true
                                                maximumLineCount: 4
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
                                            Controls.Label {
                                                text: "Atualizada em " + root.formatDate(modelData.atualizada_em)
                                                Layout.fillWidth: true
                                                font.pixelSize: 11
                                                color: Kirigami.Theme.disabledTextColor
                                            }
                                        }
                                        onClicked: root.openEditor(modelData)
                                    }
                                }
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
