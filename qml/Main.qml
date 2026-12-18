import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker
import "pages/Domain.js" as D

ApplicationWindow {
    id: window
    visible: true
    width: 1180
    height: 780
    minimumWidth: 360
    minimumHeight: 560
    title: "DnD Tracker"
    color: Theme.background

    // Android 15+ is edge-to-edge. Qt 6.8 does not expose the newer SafeArea
    // attached API we use on later Qt, so keep compact conservative insets here.
    readonly property int systemTopInset: Qt.platform.os === "android" ? 28 : 0
    readonly property int systemBottomInset: Qt.platform.os === "android" ? 24 : 0

    // Propagate the Catppuccin palette into native/default Qt Quick Controls.
    palette.window: Theme.background
    palette.windowText: Theme.text
    palette.base: Theme.surfaceRaised
    palette.alternateBase: Theme.surface
    palette.text: Theme.text
    palette.button: Theme.surfaceRaised
    palette.buttonText: Theme.text
    palette.brightText: Theme.rosewater
    palette.light: Theme.surfaceHover
    palette.midlight: Theme.surfaceRaised
    palette.mid: Theme.border
    palette.dark: Theme.mantle
    palette.shadow: Theme.crust
    palette.highlight: Theme.accent
    palette.highlightedText: Theme.onAccent
    palette.link: Theme.link
    palette.linkVisited: Theme.mauve
    palette.toolTipBase: Theme.surfaceRaised
    palette.toolTipText: Theme.text
    palette.placeholderText: Theme.textMuted
    palette.accent: Theme.accent

    palette.disabled.window: Theme.background
    palette.disabled.windowText: Theme.overlay0
    palette.disabled.base: Theme.surface
    palette.disabled.alternateBase: Theme.surface
    palette.disabled.text: Theme.overlay0
    palette.disabled.button: Theme.surfaceRaised
    palette.disabled.buttonText: Theme.overlay0
    palette.disabled.brightText: Theme.subtext0
    palette.disabled.light: Theme.surface1
    palette.disabled.midlight: Theme.surface0
    palette.disabled.mid: Theme.surface2
    palette.disabled.dark: Theme.mantle
    palette.disabled.shadow: Theme.crust
    palette.disabled.highlight: Theme.surface1
    palette.disabled.highlightedText: Theme.subtext0
    palette.disabled.link: Theme.overlay1
    palette.disabled.linkVisited: Theme.overlay1
    palette.disabled.toolTipBase: Theme.surfaceRaised
    palette.disabled.toolTipText: Theme.subtext0
    palette.disabled.placeholderText: Theme.overlay0
    palette.disabled.accent: Theme.overlay1

    property int section: 0
    readonly property bool compact: width < 760

    function flushEditors() {
        return notesPage.flushNote() && (contentStack.depth <= 1 || contentStack.currentItem.save())
    }

    function navigate(index) {
        if (!flushEditors()) return false
        if (contentStack.depth > 1) contentStack.pop(null,StackView.Immediate)
        section = index
        return true
    }

    onClosing: function(event) {
        if (!flushEditors()) event.accepted = false
        else if (Qt.platform.os === "android" && contentStack.depth > 1) {
            event.accepted = false
            contentStack.pop()
        }
    }
    Connections {
        target: Qt.application
        function onStateChanged() {
            if (Qt.application.state !== Qt.ApplicationActive) {
                window.flushEditors()
                Initiative.flush()
            }
        }
    }
    Component.onCompleted: campaign.initialize()
    Campaign {
        id: campaign
        objectName: "campaign"
        onNotice: message => { toastLabel.text = message; toast.open(); toastTimer.restart() }
        onInspect: row => card.start(row)
        onCompose: row => recordEditor.start(row)
        onChoose: query => { searchInput.text = query; lookup.open() }
        onGive: (entry,owner) => itemEditor.start(entry,owner || inventory.owner.id,
            owner && owner === inventory.owner.id && inventory.bag ? inventory.bag.id : "")
        onOpenNote: (path,title) => { if (window.navigate(2)) notesPage.openNote(path,title) }
        onOpenHero: path => { if (window.navigate(1)) window.showCharacter(path) }
        onShowPack: owner => { if (window.navigate(4)) inventory.select(owner) }
    }
    RecordCard { id: card; objectName: "article"; desk: campaign }
    RecordEditor { id: recordEditor; objectName: "editRecord"; desk: campaign }
    ItemEditor { id: itemEditor; objectName: "editItem"; desk: campaign }
    Shortcut { sequence: "Ctrl+K"; onActivated: campaign.choose("") }

    Popup {
        id: lookup
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(570,parent.width-20)
        height: parent.height*0.78
        modal: true
        focus: true
        onOpened: searchInput.forceActiveFocus()
        background: Rectangle { radius: Theme.radius; color: Theme.background; border.color: Theme.border }
        contentItem: ColumnLayout {
            RowLayout {
                Layout.fillWidth: true
                TextField { id: searchInput; Layout.fillWidth: true; implicitHeight: 44; placeholderText: "Поиск по кампании" }
                AppButton { text: "×"; implicitWidth: 44; onClicked: lookup.close() }
            }
            EntryList {
                desk: campaign
                model: D.search(campaign.searchIndex,searchInput.text)
                onPicked: row => {
                    lookup.close()
                    if (row.kind === "owned") campaign.give(D.unique(campaign.state.inventory,row.id),row.owner)
                    else campaign.inspect(row)
                }
            }
        }
    }
    Popup {
        id: toast
        parent: Overlay.overlay
        width: Math.min(460,parent.width-24)
        x: (parent.width-width)/2
        y: window.systemTopInset + 10
        z: 1000
        padding: 14
        background: Rectangle { color: Theme.crust; radius: Theme.radius; border.color: Theme.accent }
        contentItem: Label { id: toastLabel; textFormat: Text.PlainText; wrapMode: Text.Wrap }
        Timer { id: toastTimer; interval: 3200; onTriggered: toast.close() }
    }
    Dialog {
        id: capture
        modal: true
        anchors.centerIn: Overlay.overlay
        width: Math.min(460,window.width-24)
        title: "Заметка к бою"
        contentItem: ColumnLayout {
            AppTextArea {
                id: captureText
                Layout.fillWidth: true
                Layout.preferredHeight: 140
                textFormat: TextEdit.PlainText
                placeholderText: "Что произошло?"
            }
            AppButton {
                text: "Записать в журнал"
                enabled: !!captureText.text.trim()
                primary: true
                Layout.fillWidth: true
                onClicked: {
                    const header = "## Раунд " + Initiative.round + " · " + Initiative.currentTurnName
                    if (!Notes.capture(header + "\n\n" + captureText.text)) return
                    captureText.clear()
                    capture.close()
                    campaign.notice("Запись добавлена в заметки")
                }
            }
        }
    }

    function showCharacter(path) {
        if (!App.characterDetails(path).filePath) {
            loadError.open()
            return
        }
        contentStack.push(characterSheetComponent, { filePath: path })
    }

    RowLayout {
        anchors.fill: parent
        anchors.topMargin: window.systemTopInset
        anchors.bottomMargin: (window.compact && contentStack.depth === 1) ? 0 : window.systemBottomInset
        spacing: 0

        Rectangle {
            visible: !window.compact
            Layout.preferredWidth: 220
            Layout.fillHeight: true
            color: Theme.surface
            border.width: 1
            border.color: Theme.border

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                Label {
                    text: "DnD Tracker"
                    color: Theme.text
                    font.pixelSize: 21
                    font.weight: Font.Bold
                    Layout.bottomMargin: 10
                }

                Repeater {
                    model: [
                        { text: "Инициатива", index: 0 },
                        { text: "Персонажи", index: 1 },
                        { text: "Заметки", index: 2 },
                        { text: "Справочник", index: 3 },
                        { text: "Инвентарь", index: 4 }
                    ]
                    delegate: AppButton {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData.text
                        primary: window.section === modelData.index
                        onClicked: window.navigate(modelData.index)
                    }
                }

                Item { Layout.fillHeight: true }
                AppButton {
                    Layout.fillWidth: true
                    text: "Поиск    Ctrl+K"
                    onClicked: campaign.choose("")
                }
            }
        }

        StackView {
            id: contentStack
            objectName: "sheetStack"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            initialItem: Item {
                StackLayout {
                    anchors.fill: parent
                    currentIndex: window.section
                    InitiativePage {
                        onOpenCharacter: path => window.showCharacter(path)
                        onQuickNote: capture.open()
                        onBestiary: { if (window.navigate(3)) catalog.select("beast") }
                        onReference: ref => {
                            const r = D.unique(campaign.library,ref)
                            if (r) campaign.inspect(r)
                            else campaign.notice("Статья не найдена")
                        }
                    }
                    CharactersPage {
                        onOpenCharacter: path => window.showCharacter(path)
                        onOpenInventory: path => campaign.packOwner(path)
                    }
                    NotesPage { id: notesPage; objectName: "notes"; desk: campaign }
                    CatalogPage { id: catalog; objectName: "catalog"; desk: campaign }
                    InventoryPage { id: inventory; objectName: "pack"; desk: campaign }
                }
            }
        }
    }

    footer: Rectangle {
        visible: window.compact && contentStack.depth === 1
        height: visible ? 58 + window.systemBottomInset : 0
        color: Theme.mantle
        RowLayout {
            anchors.fill: parent
            anchors.bottomMargin: window.systemBottomInset
            spacing: 0
            Repeater {
                model: ["Бой","Герои","Заметки","Справочник","Вещи"]
                delegate: ItemDelegate {
                    required property int index
                    required property string modelData
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    Layout.preferredWidth: index === 3 ? 100 : 65
                    padding: 1
                    background: Rectangle {
                        color: "transparent"
                        Rectangle { width: parent.width-10; x: 5; height: 3; color: Theme.mauve; visible: window.section === index }
                    }
                    contentItem: Label {
                        text: modelData
                        color: window.section === index ? Theme.accent : Theme.textMuted
                        font.bold: window.section === index
                        font.pixelSize: 13
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: window.navigate(index)
                }
            }
        }
    }

    Component {
        id: characterSheetComponent
        CharacterSheetHost { onBackRequested: contentStack.pop() }
    }

    Dialog {
        id: loadError
        title: "Не удалось открыть персонажа"
        anchors.centerIn: Overlay.overlay
        standardButtons: Dialog.Ok
        modal: true
    }

    Popup {
        id: errorPopup
        width: Math.min(window.width - 32, 520)
        x: (window.width - width) / 2
        y: window.systemTopInset + 18
        padding: 14
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: Rectangle {
            color: Theme.surfaceRaised
            radius: Theme.radius
            border.width: 1
            border.color: Theme.danger
        }
        contentItem: Label {
            text: App.lastError
            color: Theme.text
            wrapMode: Text.WordWrap
        }
    }

    Connections {
        target: App
        function onLastErrorChanged() {
            if (App.lastError.length > 0) errorPopup.open()
        }
    }
}
