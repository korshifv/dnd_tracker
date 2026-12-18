import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker
import "Domain.js" as D

Panel {
    id: panel
    required property var desk
    property string recordId: ""
    property string kind: "rule"
    readonly property bool beast: kind === "beast"
    readonly property bool goods: kind === "item"
    heading: desk.labels[kind] + (recordId ? "  /  Правка" : "  /  Новая запись")
    closePolicy: Popup.CloseOnEscape
    fraction: 0.94

    function start(r) {
        kind = r.kind
        recordId = r.id && D.unique(desk.state.records,r.id) ? r.id : ""
        nameBox.text = r.title || ""
        category.text = r.category || ""
        source.text = r.source || "Моя кампания"
        edition.currentIndex = Math.max(0,desk.editions.indexOf(r.edition))
        desc.text = D.readable(desk.all,r.body)
        hp.text = String(r.hp || 10)
        ac.text = String(r.ac === undefined ? 10 : r.ac)
        bonus.text = String(r.bonus || 0)
        cr.text = r.cr || "1"
        habitat.text = r.env || ""
        sizeBox.text = r.size || "Средний"
        speed.text = r.speed || "30"
        stats.text = r.stats || "10 / 10 / 10 / 10 / 10 / 10"
        traits.text = r.traits || ""
        skills.text = r.skills || ""
        action.text = r.action || ""
        hit.text = String(r.hit || 0)
        dice.text = r.dice || "1d6"
        weight.text = String(r.weight || 0)
        maximum.text = String(r.max || 0)
        recovery.text = r.recovery || ""
        bag.checked = !!r.bag
        warning.text = ""
        open()
    }
    function submit() {
        let r = {id:recordId || Vault.newId(),kind:kind,title:nameBox.text.trim(),body:D.pin(desk.all,desc.text),
                 source:source.text.trim(),edition:edition.currentText,category:category.text.trim()}
        if (beast) Object.assign(r,{hp:Number(hp.text),ac:Number(ac.text),bonus:Number(bonus.text),
            cr:cr.text.trim(),env:habitat.text.trim(),size:sizeBox.text.trim(),speed:speed.text,
            stats:stats.text,traits:traits.text,skills:skills.text,action:action.text,
            hit:Number(hit.text),dice:dice.text.trim()})
        if (goods) Object.assign(r,{weight:Number(weight.text.replace(",",".")),max:Number(maximum.text),
            recovery:recovery.text,bag:bag.checked})
        if (desk.putRecord(r)) { close(); desk.inspect(r) }
        else warning.text = desk.problem
    }

    Field { id: nameBox; caption: "Название" }
    RowLayout {
        Layout.fillWidth: true
        Field { id: category; caption: panel.beast ? "Тип" : "Категория"; Layout.preferredWidth: 140 }
        ComboBox {
            id: edition
            model: panel.desk.editions
            Layout.fillWidth: true
            Layout.preferredWidth: 130
            Layout.alignment: Qt.AlignBottom
            implicitHeight: 44
        }
    }
    Field { id: source; caption: "Источник" }
    GridLayout {
        visible: panel.beast
        Layout.fillWidth: true
        columns: 3
        uniformCellWidths: true
        Field { id: hp; caption: "HP" }
        Field { id: ac; caption: "КД" }
        Field { id: bonus; caption: "Инициатива ±" }
        Field { id: cr; caption: "Опасность" }
        Field { id: sizeBox; caption: "Размер" }
        Field { id: habitat; caption: "Среда" }
    }
    Field { id: speed; visible: panel.beast; caption: "Скорость, футы" }
    Field { id: stats; visible: panel.beast; caption: "СИЛ / ЛОВ / ТЕЛ / ИНТ / МДР / ХАР" }
    Field { id: skills; visible: panel.beast; caption: "Навыки и спасброски" }
    Field { id: traits; visible: panel.beast; caption: "Особенности, чувства, сопротивления" }
    Field { id: action; visible: panel.beast; caption: "Основное действие" }
    RowLayout {
        Layout.fillWidth: true
        visible: panel.beast
        Field { id: hit; caption: "К попаданию" }
        Field { id: dice; caption: "Бросок урона" }
    }
    RowLayout {
        visible: panel.goods
        Layout.fillWidth: true
        Field { id: weight; caption: "Вес, фунты" }
        Field { id: maximum; caption: "Макс. зарядов" }
    }
    Field { id: recovery; visible: panel.goods; caption: "Восстановление зарядов" }
    CheckBox { id: bag; visible: panel.goods; text: "Контейнер" }
    Label { text: "Описание · Markdown и [[ссылки]]"; color: Theme.textMuted }
    AppTextArea {
        id: desc
        Layout.fillWidth: true
        Layout.minimumHeight: 144
        textFormat: TextEdit.PlainText
    }
    Label { id: warning; visible: !!text; Layout.fillWidth: true; wrapMode: Text.Wrap; color: Theme.red }
    actionText: "Сохранить"
    onSubmitted: submit()
}
