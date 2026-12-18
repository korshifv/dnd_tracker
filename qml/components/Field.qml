import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker

ColumnLayout {
    id: root
    property string caption
    property alias text: field.text
    property alias hint: field.placeholderText
    property alias inputMethodHints: field.inputMethodHints
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: 4
    Label {
        text: root.caption
        color: Theme.textMuted
        font.pixelSize: 12
        Layout.fillWidth: true
        elide: Text.ElideRight
    }
    TextField {
        id: field
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: 44
        selectByMouse: true
        Accessible.name: root.caption
    }
}
