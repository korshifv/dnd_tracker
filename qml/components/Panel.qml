import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker

Popup {
    id: panel
    property string heading: ""
    property string actionText: ""
    signal submitted()
    property bool small: parent.width < 720
    property int preferredWidth: 570
    property real fraction: 0.88
    default property alias fields: body.data
    parent: Overlay.overlay
    modal: true
    focus: true
    width: Math.min(preferredWidth, parent.width)
    height: Math.min(parent.height - 24, Math.max(270, parent.height * fraction))
    x: Math.round((parent.width - width) / 2)
    y: small ? parent.height - height : Math.round((parent.height-height)/2)
    padding: 16
    bottomPadding: Qt.platform.os === "android" ? 36 : 16
    background: Rectangle {
        color: Theme.surface
        radius: Theme.radiusLarge
        border.color: Theme.border
    }
    function resetScroll() { if (scroll.contentItem) scroll.contentItem.contentY = 0 }
    onAboutToShow: resetScroll()
    contentItem: ColumnLayout {
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            Label {
                text: panel.heading
                font.pixelSize: 20
                font.bold: true
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
            AppButton { text: "×"; implicitWidth: 44; Accessible.name: "Закрыть"; onClicked: panel.close() }
        }
        AppButton { visible: !!panel.actionText; primary: true; Layout.fillWidth: true; text: panel.actionText; onClicked: panel.submitted() }
        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            ColumnLayout {
                id: body
                width: scroll.availableWidth
                spacing: 12
            }
        }
    }
}
