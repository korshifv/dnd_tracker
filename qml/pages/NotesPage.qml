import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import QtQuick.Dialogs as FileDialogs
import DndTracker
import "Domain.js" as D

Item {
    id: page
    required property var desk
    property string currentPath: ""
    property string selectedFolder: ""
    property string original: ""
    property string savedText: ""
    property bool previewMode: false
    property var tabs: []
    property var positions: ({})
    property var folded: []
    readonly property bool wide: width >= 820
    readonly property var active: desk.files.find(x => x.kind === "note" && x.key === currentPath)
    readonly property bool dirty: currentPath && savedText !== editor.text
    readonly property string currentTitle: titleFor(currentPath)
    readonly property var outgoing: D.links(desk.all,dirty ? D.pin(desk.all,editor.text,original) : original)
    readonly property var incoming: active ? D.backlinks(desk.all,active.id) : []
    readonly property var results: D.search(desk.files.filter(x => x.kind === "note"),filter.text)
    property bool pinnedOnly: false
    readonly property var pending: editor.text.slice(0,editor.cursorPosition).match(/\[\[([^\]\n|]*)$/)
    readonly property var matches: pending ? D.search(desk.all.filter(x => x.id !== (page.active || {}).id),pending[1]).slice(0,12) : []
    Settings { id: preferences; category: "notebook"; property string stars: "[]" }
    readonly property var stars: {
        try {
            const ids = JSON.parse(preferences.stars)
            if (Array.isArray(ids)) return ids
        } catch(e) { }
        return []
    }
    function titleFor(path) { return path.split("/").pop().replace(/\.md$/i,"") }
    function flushNote() {
        saveTimer.stop()
        if (!dirty) return true
        const encoded = D.pin(desk.all,editor.text,original)
        if (!Notes.saveText(currentPath,encoded)) return false
        original = encoded
        savedText = editor.text
        desk.noteChanged(currentPath,encoded)
        return true
    }
    function openNote(path,title) {
        if (!flushNote()) return false
        if (currentPath) positions[currentPath] = editor.cursorPosition
        const body = Notes.loadText(path)
        if (typeof body !== "string") return false
        currentPath = path
        selectedFolder = path.slice(0,Math.max(0,path.lastIndexOf("/")))
        original = body
        savedText = D.readable(desk.all,body)
        editor.text = savedText
        editor.cursorPosition = Math.min(savedText.length,positions[path] || 0)
        if (tabs.indexOf(path) < 0) tabs = tabs.concat([path])
        previewMode = false
        treeDrawer.close()
        side.close()
        return true
    }
    function closeTab(path) {
        if (!flushNote()) return
        tabs = tabs.filter(t => t !== path)
        if (currentPath === path) {
            currentPath = ""
            savedText = ""
            editor.clear()
            if (tabs.length) openNote(tabs[tabs.length-1],"")
        }
    }
    function insert(before, after) {
        const a = editor.selectionStart, b = editor.selectionEnd
        const text = editor.text.slice(a,b)
        editor.remove(a,b)
        editor.insert(a,before + text + after)
        editor.cursorPosition = a + before.length + text.length
        editor.forceActiveFocus()
    }
    function complete(row) {
        if (!pending) return
        const start = editor.cursorPosition-pending[0].length
        const end = editor.cursorPosition + (editor.text.slice(editor.cursorPosition).startsWith("]]") ? 2 : 0)
        editor.remove(start,end)
        editor.insert(start,D.readable(desk.all,D.tag(row)))
        editor.forceActiveFocus()
    }
    function moveEntry(index,folder) {
        if (flushNote()) Notes.moveAt(index,folder)
    }
    function create() {
        if (!flushNote()) return
        newName.clear()
        templateBox.currentIndex = 0
        newDialog.open()
    }
    function rowVisible(path,isFolder) {
        if (filter.text || pinnedOnly) return !isFolder && results.some(x =>
            x.key === path && (!pinnedOnly || stars.indexOf(x.id) >= 0))
        return !folded.some(x => path.startsWith(x+"/"))
    }

    Connections {
        target: Notes
        function onPathChanged(from,to) {
            function remap(p) { return p === from || p.startsWith(from+"/") ? to + p.slice(from.length) : p }
            page.tabs = page.tabs.map(remap)
            page.folded = page.folded.map(remap)
            page.currentPath = remap(page.currentPath)
            page.selectedFolder = remap(page.selectedFolder)
            let next = {}
            for (const p of Object.keys(page.positions)) next[remap(p)] = page.positions[p]
            page.positions = next
        }
        function onNoteCreated(path,title) {
            if (!page.openNote(path,title)) return
            const bodies = ["","## События\n\n## Решения\n\n## Что дальше\n",
                "## Кто это\n\n## Чего хочет\n\n## Связи\n","## Цель\n\n- [ ] Первый шаг\n\n## Награда\n",
                "## Место\n\n## Кто здесь\n\n## Тайны\n"]
            const template = bodies[templateBox.currentIndex]
            if (template) {
                editor.text = "# " + title + "\n\n" + template
                page.flushNote()
            }
            editor.forceActiveFocus()
        }
    }
    Timer { id: saveTimer; interval: 650; onTriggered: page.flushNote() }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        Item { id: dock; Layout.preferredWidth: 268; Layout.fillHeight: true; visible: page.wide }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: page.wide ? 16 : 10
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                AppButton { visible: !page.wide; text: "☰"; implicitWidth: 44; onClicked: treeDrawer.open() }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 2
                    Label {
                        Layout.fillWidth: true
                        text: page.currentTitle || "Заметки"
                        textFormat: Text.PlainText
                        font.bold: true
                        font.pixelSize: 19
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        text: page.dirty ? "Не сохранено" : page.currentPath || "Личные записи"
                        font.pixelSize: 11
                        color: page.dirty ? Theme.peach : Theme.textMuted
                        elide: Text.ElideMiddle
                    }
                }
                AppButton {
                    visible: !!page.currentPath
                    text: page.previewMode ? "Правка" : "Читать"
                    primary: page.previewMode
                    onClicked: { page.previewMode = !page.previewMode; if (page.previewMode) Qt.inputMethod.hide() }
                }
                AppButton { text: "↗"; implicitWidth: 44; visible: !!page.currentPath; Accessible.name: "Связи"; onClicked: side.open() }
                AppButton { text: "+"; implicitWidth: 44; primary: true; onClicked: page.create() }
            }
            ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                visible: count > 1
                clip: true
                spacing: 6
                orientation: ListView.Horizontal
                model: page.tabs
                currentIndex: page.tabs.indexOf(page.currentPath)
                delegate: Row {
                    required property string modelData
                    AppButton {
                        text: page.titleFor(parent.modelData)
                        width: Math.min(148,implicitWidth)
                        primary: parent.modelData === page.currentPath
                        onClicked: page.openNote(parent.modelData,text)
                    }
                    AppButton { text: "×"; implicitWidth: 38; onClicked: page.closeTab(parent.modelData) }
                }
            }
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !page.currentPath
                Column {
                    anchors.centerIn: parent
                    spacing: 13
                    Label { text: "Журнал кампании"; font.bold: true; font.pixelSize: 22; color: Theme.accent }
                    AppButton { width: parent.width; text: "Создать запись"; primary: true; onClicked: page.create() }
                    AppButton { width: parent.width; text: "Найти запись"; onClicked: { if (!page.wide) treeDrawer.open(); filter.forceActiveFocus() } }
                }
            }
            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                visible: !!page.currentPath && !page.previewMode
                AppTextArea {
                    id: editor
                    font.pixelSize: 16
                    textFormat: TextEdit.PlainText
                    placeholderText: "Markdown · введите [[ для поиска связей"
                    onTextChanged: if (page.currentPath && text !== page.savedText) saveTimer.restart()
                }
            }
            ScrollView {
                id: reader
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                visible: page.previewMode && !!page.currentPath
                clip: true
                Text {
                    width: reader.availableWidth
                    padding: 8
                    color: Theme.text
                    linkColor: Theme.sapphire
                    font.pixelSize: 16
                    lineHeight: 1.3
                    wrapMode: Text.Wrap
                    textFormat: Text.MarkdownText
                    baseUrl: Notes.mediaBase()
                    text: D.display(page.desk.all,page.dirty ? D.pin(page.desk.all,editor.text,page.original) : page.original,width-22)
                    onLinkActivated: link => page.desk.follow(link)
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(132,count * 44)
                visible: !!page.currentPath && !page.previewMode && count > 0
                clip: true
                model: page.matches
                delegate: AppButton {
                    required property var modelData
                    width: ListView.view.width
                    text: page.desk.labels[modelData.kind] + "   ·   " + (modelData.kind === "note" ? modelData.key : modelData.title)
                    focusPolicy: Qt.NoFocus
                    onClicked: page.complete(modelData)
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                visible: !!page.currentPath && !page.previewMode
                orientation: ListView.Horizontal
                spacing: 4
                clip: true
                model: ["[[","B","I","H","☑","↶","↷","•","❝","Фото"]
                delegate: AppButton {
                    required property int index
                    required property string modelData
                    implicitWidth: index === 9 ? 74 : 44
                    text: modelData
                    focusPolicy: Qt.NoFocus
                    onClicked: {
                        if (index === 9) picker.open()
                        else if (index === 5) editor.undo()
                        else if (index === 6) editor.redo()
                        else page.insert(["[[","**","*","## ","- [ ] ","","","- ","> "][index],
                                         ["]]","**","*","","","","","",""][index])
                    }
                }
            }
        }
    }
    FileDialogs.FileDialog {
        id: picker
        title: "Прикрепить изображение"
        nameFilters: ["Изображения (*.jpg *.jpeg *.png *.webp)"]
        onAccepted: {
            const tag = Notes.attach(selectedFile,page.currentPath)
            if (tag) {
                editor.insert(editor.cursorPosition,"\n\n"+tag+"\n\n")
                page.flushNote()
            }
        }
    }
    Drawer {
        id: treeDrawer
        edge: Qt.LeftEdge
        width: Math.min(354,page.width*0.9)
        height: Overlay.overlay.height
        interactive: page.visible && !page.wide
        padding: 0
        topPadding: Qt.platform.os === "android" ? 30 : 0
        bottomPadding: Qt.platform.os === "android" ? 26 : 0
        onOpened: filter.clear()
    }
    Rectangle {
        parent: page.wide ? dock : treeDrawer.contentItem
        anchors.fill: parent
        color: Theme.surface
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 9
            spacing: 7
            RowLayout {
                Layout.fillWidth: true
                Label { text: "Записи"; font.pixelSize: 18; font.bold: true; Layout.fillWidth: true }
                AppButton { text: "★"; primary: page.pinnedOnly; implicitWidth: 44; onClicked: page.pinnedOnly = !page.pinnedOnly }
                AppButton { text: "+ Папка"; onClicked: { folderName.clear(); folderDialog.open() } }
            }
            TextField { id: filter; Layout.fillWidth: true; implicitHeight: 44; placeholderText: "Текст, название, #тег" }
            AppButton {
                Layout.fillWidth: true
                text: page.selectedFolder ? "↑   /" + page.selectedFolder : "Корень заметок"
                onClicked: page.selectedFolder = ""
                DropArea {
                    anchors.fill: parent
                    onDropped: drop => { if (drop.source) page.moveEntry(drop.source.index,"") }
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: Notes
                ScrollBar.vertical: ScrollBar {}
                delegate: Rectangle {
                    id: row
                    required property int index
                    required property string title
                    required property string relativePath
                    required property bool isFolder
                    required property int depth
                    width: ListView.view.width
                    height: page.rowVisible(relativePath,isFolder) ? 48 : 0
                    visible: height > 0
                    color: dropTarget.containsDrag || page.currentPath === relativePath ||
                           page.selectedFolder === relativePath ? Theme.surfaceRaised : "transparent"
                    radius: Theme.radiusSmall
                    Drag.active: drag.active
                    Drag.source: row
                    Drag.hotSpot: drag.centroid.position
                    function actions() {
                        editDialog.row = row.index
                        editDialog.path = row.relativePath
                        renameName.text = row.title
                        editDialog.open()
                    }
                    RowLayout {
                        anchors.fill: parent
                        spacing: 0
                        ItemDelegate {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            leftPadding: 5 + Math.min(row.depth,6)*12
                            onPressAndHold: row.actions()
                            onClicked: {
                                if (row.isFolder) {
                                    page.selectedFolder = row.relativePath
                                    const f = page.folded
                                    page.folded = f.indexOf(row.relativePath) >= 0 ?
                                        f.filter(p => p !== row.relativePath) : f.concat([row.relativePath])
                                } else page.openNote(row.relativePath,row.title)
                            }
                            contentItem: Label {
                                color: row.isFolder ? Theme.accent : Theme.text
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: (row.isFolder ? (page.folded.indexOf(row.relativePath) >= 0 ? "▸  " : "▾  ") : "") +
                                      (filter.text ? row.relativePath : row.title)
                            }
                        }
                        AppButton { implicitWidth: 42; text: "···"; onClicked: row.actions() }
                    }
                    DragHandler {
                        id: drag
                        target: null
                        acceptedDevices: PointerDevice.Mouse
                        onActiveChanged: if (!active) row.Drag.drop()
                    }
                    DropArea {
                        id: dropTarget
                        anchors.fill: parent
                        enabled: row.isFolder && !drag.active
                        onDropped: drop => { if (drop.source) page.moveEntry(drop.source.index,row.relativePath) }
                    }
                }
            }
        }
    }
    Drawer {
        id: side
        edge: Qt.RightEdge
        interactive: page.visible && !!page.currentPath
        width: Math.min(370,page.width*0.9)
        height: Overlay.overlay.height
        topPadding: Qt.platform.os === "android" ? 34 : 14
        padding: 14
        contentItem: ColumnLayout {
            AppButton {
                Layout.fillWidth: true
                text: page.active && page.stars.indexOf(page.active.id) >= 0 ? "★  Убрать из избранного" : "☆  В избранное"
                onClicked: {
                    if (!page.active) return
                    const id = page.active.id
                    preferences.stars = JSON.stringify(page.stars.indexOf(id) >= 0 ?
                        page.stars.filter(x => x !== id) : page.stars.concat([id]))
                }
            }
            Label { text: "Из этой заметки"; font.bold: true }
            EntryList { desk: page.desk; model: page.outgoing; emptyText: "Нет ссылок"; onPicked: row => { side.close(); page.desk.inspect(row) } }
            Label { text: "Ссылаются сюда"; font.bold: true }
            EntryList { desk: page.desk; model: page.incoming; emptyText: "Нет ссылок"; onPicked: row => { side.close(); page.desk.inspect(row) } }
        }
    }
    Dialog {
        id: newDialog
        title: "Новая запись"
        anchors.centerIn: Overlay.overlay
        width: Math.min(350,page.width-14)
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: ColumnLayout {
            Label { text: "/" + page.selectedFolder; elide: Text.ElideMiddle; Layout.fillWidth: true }
            TextField { id: newName; Layout.fillWidth: true; placeholderText: "Название" }
            ComboBox { id: templateBox; Layout.fillWidth: true; model: ["Чистый лист","Сессия","Персонаж","Задание","Локация"] }
        }
        onAccepted: Notes.createNote(page.selectedFolder,newName.text)
    }
    Dialog {
        id: folderDialog
        title: "Новая папка"
        anchors.centerIn: Overlay.overlay
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: TextField { id: folderName; placeholderText: "Название" }
        onAccepted: Notes.createFolder(page.selectedFolder,folderName.text)
    }
    Dialog {
        id: editDialog
        property int row: -1
        property string path: ""
        title: "Управление"
        anchors.centerIn: Overlay.overlay
        width: Math.min(350,page.width-14)
        modal: true
        contentItem: ColumnLayout {
            TextField { id: renameName; Layout.fillWidth: true }
            AppButton {
                text: "Переименовать"
                Layout.fillWidth: true
                onClicked: if (page.flushNote() && Notes.renameAt(editDialog.row,renameName.text)) editDialog.close()
            }
            ComboBox {
                id: destination
                Layout.fillWidth: true
                model: editDialog.visible ? ["/"].concat(Notes.folders()) : []
            }
            AppButton {
                text: "Переместить"
                Layout.fillWidth: true
                onClicked: {
                    page.moveEntry(editDialog.row,destination.currentIndex > 0 ? destination.currentText : "")
                    editDialog.close()
                }
            }
            AppButton {
                text: "Удалить…"
                Layout.fillWidth: true
                danger: true
                onClicked: { editDialog.close(); removeDialog.open() }
            }
        }
    }
    Dialog {
        id: removeDialog
        title: "Удалить вместе с содержимым?"
        anchors.centerIn: Overlay.overlay
        width: Math.min(350,page.width-14)
        modal: true
        standardButtons: Dialog.Yes | Dialog.Cancel
        contentItem: Label { text: editDialog.path; wrapMode: Text.Wrap }
        onAccepted: {
            const matchesPath = p => p === editDialog.path || p.startsWith(editDialog.path + "/")
            if (!page.flushNote() || !Notes.removeAt(editDialog.row)) return
            page.tabs = page.tabs.filter(p => !matchesPath(p))
            if (matchesPath(page.selectedFolder)) page.selectedFolder = ""
            if (matchesPath(page.currentPath)) page.closeTab(page.currentPath)
        }
    }
}
