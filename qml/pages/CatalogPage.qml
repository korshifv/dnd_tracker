import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker
import "Domain.js" as D

Item {
    id: page
    required property var desk
    property string kind: "rule"
    function select(k) {
        kind = k
        query.clear()
        edition.currentIndex = 0
        category.currentIndex = 0
        habitat.currentIndex = 0
        sizeFilter.currentIndex = 0
        crFilter.currentIndex = 0
    }
    readonly property var rows: desk.library.filter(x => x.kind === kind)
    function options(key, label) {
        const values = rows.map(x => x[key]).filter((v,i,a) => v && a.indexOf(v) === i).sort()
        return [label].concat(values)
    }
    function match(box, value) { return box.currentIndex <= 0 || box.currentText === value }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            Label { text: "Справочник"; font.pixelSize: 23; font.bold: true; Layout.fillWidth: true }
            AppButton { text: "Поиск"; onClicked: page.desk.choose("") }
            AppButton {
                text: "+"; implicitWidth: 44; primary: true
                Accessible.name: "Новая запись"
                onClicked: page.desk.compose({kind:page.kind})
            }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: page.width < 570 ? 2 : 4
            Repeater {
                model: page.desk.kinds
                AppButton {
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 100
                    primary: page.kind === modelData
                    text: page.desk.labels[modelData]
                    onClicked: page.select(modelData)
                }
            }
        }
        TextField {
            id: query
            Layout.fillWidth: true
            implicitHeight: 44
            placeholderText: "Название, текст или источник"
            selectByMouse: true
        }
        RowLayout {
            Layout.fillWidth: true
            ComboBox { id: edition; model: ["Все редакции"].concat(page.desk.editions); Layout.fillWidth: true; Layout.preferredWidth: 120; implicitHeight: 42 }
            ComboBox { id: category; model: page.options("category","Все категории"); Layout.fillWidth: true; Layout.preferredWidth: 120; implicitHeight: 42 }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: page.kind === "beast"
            ComboBox { id: crFilter; model: page.options("cr","ПО"); Layout.fillWidth: true; Layout.preferredWidth: 65; implicitHeight: 42 }
            ComboBox { id: sizeFilter; model: page.options("size","Размер"); Layout.fillWidth: true; Layout.preferredWidth: 115; implicitHeight: 42 }
            ComboBox { id: habitat; model: page.options("env","Среда"); Layout.fillWidth: true; Layout.preferredWidth: 115; implicitHeight: 42 }
        }
        EntryList {
            id: entries
            desk: page.desk
            model: D.search(page.rows,query.text).filter(x =>
                page.match(edition,x.edition) && page.match(category,x.category) &&
                (page.kind !== "beast" || (page.match(crFilter,x.cr) && page.match(sizeFilter,x.size) && page.match(habitat,x.env))))
            onPicked: row => page.desk.inspect(row)
        }
    }
}
