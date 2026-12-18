import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker
import QtQuick.Dialogs as Files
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
            AppButton { text: "···"; implicitWidth: 44; Accessible.name: "Сборники"; onClicked: packs.open() }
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

    Dialog {
        id: packs
        anchors.centerIn: Overlay.overlay
        width: Math.min(364,page.width-20)
        modal: true
        title: "Мои сборники"
        contentItem: ColumnLayout {
            Label {
                text: "Импорт добавляет новые статьи, предметы, заклинания и существ. Совпадающие ID пропускаются."
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            AppButton {
                text: "Импорт JSON"
                Layout.fillWidth: true
                primary: true
                onClicked: { packs.close(); loadPack.open() }
            }
            AppButton {
                text: "Экспорт своих записей · " + page.desk.state.records.length
                Layout.fillWidth: true
                enabled: page.desk.state.records.length > 0
                onClicked: { packs.close(); savePack.open() }
            }
        }
    }
    Files.FileDialog {
        id: loadPack
        nameFilters: ["Сборники (*.json)"]
        title: "Открыть сборник"
        onAccepted: {
            const raw = Vault.readCollection(selectedFile)
            if (!raw) return
            try {
                const result = D.collection(raw,page.desk.all.concat(page.desk.state.inventory))
                const next = D.copy(page.desk.state)
                next.records = next.records.concat(result.accepted)
                if (result.accepted.length && !page.desk.save(next)) return
                page.desk.notice("Добавлено " + result.accepted.length + " · Пропущено " + result.skipped)
            } catch (e) { page.desk.notice("Ошибка сборника · " + e.message) }
        }
    }
    Files.FileDialog {
        id: savePack
        fileMode: Files.FileDialog.SaveFile
        defaultSuffix: "json"
        nameFilters: ["Сборники (*.json)"]
        title: "Сохранить сборник"
        onAccepted: {
            const data = {format:"dnd-tracker-catalog-1",records:page.desk.state.records}
            if (Vault.exportCollection(selectedFile,JSON.stringify(data,null,2)))
                page.desk.notice("Сборник сохранён")
        }
    }
}
