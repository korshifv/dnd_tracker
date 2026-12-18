import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker
import "Domain.js" as D

Item {
    id: page
    required property var desk
    property string ownerId: "party"
    property string folder: ""
    readonly property var owner: D.unique(desk.owners,ownerId) || desk.owners[0]
    readonly property var items: desk.state.inventory.filter(x => x.owner === owner.id)
    readonly property var bag: D.unique(items,folder)
    readonly property real weight: items.reduce((a,x) => a + x.qty*x.weight,0)
    readonly property real limit: owner.kind === "hero" ? Number(App.characterDetails(owner.filePath).str || 0)*15 : 0
    readonly property int attuned: items.filter(x => x.attuned).length
    function select(id) {
        ownerId = id || "party"
        folder = ""
        query.clear()
        onlyWorn.checked = false
    }
    function adjust(r, delta) {
        const updated = Object.assign({},r)
        if (r.max > 0) updated.left += delta
        else updated.qty += delta
        desk.putItem(updated)
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            Label { text: "Инвентарь"; font.bold: true; font.pixelSize: 23; Layout.fillWidth: true }
            AppButton { text: "Выдать"; onClicked: requestItem.open() }
            AppButton { text: "+"; Accessible.name: "Новый предмет"; primary: true; implicitWidth: 44; onClicked: page.desk.give({},page.owner.id) }
        }
        ComboBox {
            Layout.fillWidth: true
            implicitHeight: 46
            model: page.desk.owners
            textRole: "title"
            currentIndex: Math.max(0,page.desk.owners.findIndex(x => x.id === page.ownerId))
            onActivated: index => page.select(page.desk.owners[index].id)
        }
        RowLayout {
            Layout.fillWidth: true
            Label {
                text: page.weight.toFixed(2) + (page.limit ? " / " + page.limit : "") + " фнт"
                font.bold: true
                color: page.limit && page.weight > page.limit ? Theme.red : Theme.green
                Layout.fillWidth: true
            }
            Label { visible: !!page.limit; text: "Настройка  " + page.attuned + " / 3"; color: Theme.accent }
        }
        ProgressBar { Layout.fillWidth: true; visible: page.limit > 0; value: page.limit ? Math.min(1,page.weight/page.limit) : 0 }
        RowLayout {
            visible: page.owner.kind === "hero"
            Layout.fillWidth: true
            Label {
                text: "СИЛ × 15 · средний размер"
                color: Theme.textMuted
                font.pixelSize: 12
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            AppButton {
                text: "Из листа"
                onClicked: importer.start()
            }
        }
        RowLayout {
            Layout.fillWidth: true
            TextField { id: query; Layout.fillWidth: true; Layout.minimumWidth: 60; implicitHeight: 44; placeholderText: "Найти во всех сумках" }
            CheckBox { id: onlyWorn; visible: !!page.limit; text: "Надето" }
        }
        AppButton {
            visible: !!page.bag
            Layout.fillWidth: true
            text: page.bag ? "↑   " + page.bag.title : ""
            onClicked: page.folder = page.bag.parent || ""
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            model: D.search(page.items,query.text).filter(x => onlyWorn.checked ? !!x.slot :
                       (query.text.trim() || (x.parent || "") === (page.bag ? page.bag.id : "")))
            ScrollBar.vertical: ScrollBar {}
            Label {
                visible: list.count === 0
                anchors.centerIn: parent
                text: page.items.length ? "Здесь пусто" : "Выдайте предмет или создайте свой"
                color: Theme.textMuted
            }
            delegate: Rectangle {
                id: row
                required property var modelData
                property var r: modelData
                width: ListView.view.width
                height: 92
                color: Theme.surface
                radius: Theme.radius
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 4
                    ItemDelegate {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        padding: 3
                        onClicked: {
                            if (row.r.bag) {
                                query.clear()
                                onlyWorn.checked = false
                                page.folder = row.r.id
                            } else page.desk.give(row.r,row.r.owner)
                        }
                        contentItem: ColumnLayout {
                            spacing: 2
                            Label {
                                Layout.fillWidth: true
                                text: (row.r.bag ? "▸  " : "") + row.r.title
                                color: row.r.bag ? Theme.yellow : Theme.text
                                font.bold: true
                                font.pixelSize: 16
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                            Label {
                                Layout.fillWidth: true
                                color: Theme.textMuted
                                elide: Text.ElideRight
                                text: (row.r.weight * row.r.qty).toFixed(2) + " фнт" +
                                    (row.r.slot ? " · " + row.r.slot : "") + (row.r.attuned ? " · настроено" : "")
                            }
                            Label {
                                text: row.r.max ? "Заряды   " + row.r.left + " / " + row.r.max :
                                    row.r.bag ? "Внутри   " + (D.descendants(page.items,row.r.id).length-1) : "Количество   " + row.r.qty
                                color: Theme.accent
                                font.pixelSize: 12
                            }
                        }
                    }
                    AppButton {
                        text: "−"; implicitWidth: 44
                        visible: !row.r.bag && !row.r.slot && !row.r.attuned || row.r.max > 0
                        enabled: row.r.max ? row.r.left > 0 : row.r.qty > 1
                        onClicked: page.adjust(row.r,-1)
                    }
                    AppButton {
                        text: "+"; implicitWidth: 44
                        visible: !row.r.bag && !row.r.slot && !row.r.attuned || row.r.max > 0
                        enabled: row.r.max ? row.r.left < row.r.max : row.r.qty < 9999
                        onClicked: page.adjust(row.r,1)
                    }
                    AppButton { text: "···"; implicitWidth: 44; onClicked: page.desk.give(row.r,row.r.owner) }
                }
            }
        }
    }
    Panel {
        id: importer
        objectName: "importer"
        heading: "Снаряжение из листа"
        property var rows: []
        property string owner: ""
        readonly property int count: rows.filter(x => x.take).length
        actionText: "Перенести  ·  " + count
        function start() {
            owner = page.owner.id
            const details = App.characterDetails(page.owner.filePath)
            const rows = D.equipment(details)
            const seen = {}
            for (const x of rows) {
                const key = x.title.toLowerCase()
                x.take = !seen[key] && !page.desk.state.inventory.some(y =>
                    y.sourceLine === owner + "/" + x.raw ||
                    (y.owner === owner && y.title.toLowerCase() === key))
                seen[key] = true
            }
            importer.rows = rows
            open()
        }
        function change(index,field,value) {
            rows[index][field] = value
            rowsChanged()
        }
        onSubmitted: {
            if (!count) { page.desk.notice("Выберите хотя бы одну строку"); return }
            const next = D.copy(page.desk.state)
            for (const r of rows) if (r.take) {
                next.inventory.push({title:r.title.trim(),qty:Number(r.qty),owner:owner,
                    id:Vault.newId(),kind:"item",weight:0,left:0,max:0,parent:"",
                    sourceLine:owner + "/" + r.raw,body:"Из листа · " + r.raw})
            }
            if (page.desk.save(next)) {
                close()
                page.select(owner)
                page.desk.notice("Добавлено строк · " + count)
            }
        }
        Label {
            text: importer.rows.length ?
                "Проверьте строки и количество. Уже знакомые позиции сняты с выбора. Вес можно указать позже. Текст в листе сохранится." :
                "В этом листе нет записей в разделах снаряжения и предметов."
            wrapMode: Text.Wrap
            color: Theme.textMuted
            Layout.fillWidth: true
        }
        Repeater {
            model: importer.rows.length
            RowLayout {
                required property int index
                Layout.fillWidth: true
                CheckBox {
                    checked: importer.rows[index].take
                    onToggled: importer.change(index,"take",checked)
                }
                TextField {
                    Layout.minimumWidth: 0
                    Layout.fillWidth: true
                    implicitHeight: 44
                    text: importer.rows[index].title
                    onTextEdited: importer.change(index,"title",text)
                }
                TextField {
                    Layout.preferredWidth: 62
                    implicitHeight: 44
                    inputMethodHints: Qt.ImhDigitsOnly
                    text: String(importer.rows[index].qty)
                    onTextEdited: importer.change(index,"qty",text)
                }
            }
        }
    }
    Popup {
        id: requestItem
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(520,parent.width-22)
        height: parent.height*0.75
        modal: true
        focus: true
        onOpened: filter.clear()
        background: Rectangle { radius: Theme.radius; color: Theme.background; border.color: Theme.border }
        contentItem: ColumnLayout {
            RowLayout {
                Layout.fillWidth: true
                TextField { id: filter; Layout.fillWidth: true; implicitHeight: 44; placeholderText: "Предмет из справочника" }
                AppButton { text: "×"; implicitWidth: 44; onClicked: requestItem.close() }
            }
            EntryList {
                desk: page.desk
                model: D.search(page.desk.library.filter(x => x.kind === "item"),filter.text)
                onPicked: r => { requestItem.close(); page.desk.give(r,page.owner.id) }
            }
        }
    }
}
