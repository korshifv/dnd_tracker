import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker

ListView {
    id: view
    required property var desk
    signal picked(var entry)
    property string emptyText: "Ничего не найдено"
    Layout.fillHeight: true
    Layout.fillWidth: true
    clip: true
    spacing: 7
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}
    Label {
        anchors.centerIn: parent
        color: Theme.textMuted
        text: view.emptyText
        visible: view.count === 0
    }
    delegate: ItemDelegate {
        id: tile
        required property var modelData
        property var r: modelData
        width: ListView.view.width
        height: 85
        padding: 12
        property color tint: ({item:Theme.yellow,rule:Theme.mauve,spell:Theme.blue,
            beast:Theme.peach,hero:Theme.green,note:Theme.teal})[r.kind] || Theme.accent
        onClicked: view.picked(r)
        background: Rectangle {
            radius: Theme.radius
            color: tile.down || tile.hovered ? Theme.surfaceRaised : Theme.surface
            Rectangle { x: 0; y: 17; width: 3; height: parent.height - 34; radius: 2; color: tile.tint }
        }
        contentItem: ColumnLayout {
            spacing: 3
            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    text: tile.r.title
                    font.pixelSize: 16
                    font.bold: true
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }
                Label {
                    color: tile.tint
                    font.bold: true
                    font.pixelSize: 12
                    text: tile.r.kind === "beast" ? "ПО " + tile.r.cr : view.desk.labels[tile.r.kind]
                }
            }
            Label {
                Layout.fillWidth: true
                text: tile.r.kind === "beast" ? [tile.r.category,tile.r.size,tile.r.env].join(" · ")
                    : tile.r.kind === "note" ? tile.r.key : tile.r.kind === "hero" ? tile.r.body
                    : [tile.r.category,tile.r.edition].filter(Boolean).join(" · ")
                color: Theme.textMuted
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
            Label {
                Layout.fillWidth: true
                text: tile.r.kind === "beast" || tile.r.kind === "hero" ?
                    "HP " + tile.r.hp + "     КД " + tile.r.ac : (tile.r.body || "").replace(/\s+/g," ").replace(/\|@[\w-]+/g,"")
                color: Theme.subtext0
                font.pixelSize: 12
                textFormat: Text.PlainText
                elide: Text.ElideRight
            }
        }
    }
}
