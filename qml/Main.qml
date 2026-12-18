import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker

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

    onClosing: function(event) {
        if (!notesPage.flushNote() || (contentStack.depth > 1 && !contentStack.currentItem.save()))
            event.accepted = false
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
                        { text: "Заметки", index: 2 }
                    ]
                    delegate: AppButton {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData.text
                        primary: window.section === modelData.index
                        onClicked: {
                            if (!notesPage.flushNote() || (contentStack.depth > 1 && !contentStack.currentItem.save())) return
                            window.section = modelData.index
                            while (contentStack.depth > 1) contentStack.pop()
                        }
                    }
                }

                Item { Layout.fillHeight: true }
                Label {
                    Layout.fillWidth: true
                    text: "Qt Quick · QML"
                    color: Theme.textMuted
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }

        StackView {
            id: contentStack
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            initialItem: Item {
                StackLayout {
                    anchors.fill: parent
                    currentIndex: window.section
                    InitiativePage { onOpenCharacter: path => window.showCharacter(path) }
                    CharactersPage { onOpenCharacter: path => window.showCharacter(path) }
                    NotesPage { id: notesPage; onOpenCharacter: path => window.showCharacter(path) }
                }
            }
        }
    }

    footer: TabBar {
        visible: window.compact && contentStack.depth === 1
        currentIndex: window.section
        height: visible ? 62 + window.systemBottomInset : 0
        bottomPadding: window.systemBottomInset
        background: Rectangle {
            color: Theme.surface
            border.width: 1
            border.color: Theme.border
        }
        onCurrentIndexChanged: if (currentIndex >= 0) window.section = currentIndex
        TabButton { text: "Инициатива" }
        TabButton { text: "Персонажи" }
        TabButton { text: "Заметки" }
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
