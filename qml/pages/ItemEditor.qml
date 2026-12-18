import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker
import "Domain.js" as D

Panel {
    id: sheet
    required property var desk
    property var record: ({})
    property string ownerId: "party"
    property string containerId: ""
    readonly property bool existing: !!record.owner
    readonly property var blocked: existing ? D.descendants(desk.state.inventory,record.id) : []
    readonly property var boxes: [{id:"",title:"Без контейнера"}].concat(desk.state.inventory.filter(
        x => x.bag && x.owner === ownerId && blocked.indexOf(x.id) === -1))
    heading: existing ? "Предмет" : "Выдать предмет"
    fraction: 0.94
    closePolicy: Popup.CloseOnEscape
    function start(r,owner,folder) {
        record = r
        ownerId = owner || "party"
        containerId = r.parent || folder || ""
        titleBox.text = r.title || ""
        qty.text = String(r.qty || 1)
        weight.text = String(r.weight || 0)
        bag.checked = !!r.bag
        slot.text = r.slot || ""
        attuned.checked = !!r.attuned
        maxBox.text = String(r.max || 0)
        leftBox.text = String(existing ? r.left : (r.max || 0))
        recovery.text = r.recovery || ""
        body.text = r.body || ""
        warning.text = ""
        confirm.checked = false
        open()
    }
    function submit() {
        const updated = Object.assign({},record,{
            id:existing ? record.id : Vault.newId(),kind:"item",title:titleBox.text.trim(),
            templateId:existing ? record.templateId || "" : record.id || "",
            owner:ownerId,parent:containerId,weight:Number(weight.text.replace(",",".")),qty:Number(qty.text),
            bag:bag.checked,slot:slot.text.trim(),attuned:attuned.checked,body:body.text,
            left:Number(leftBox.text),max:Number(maxBox.text),recovery:recovery.text})
        if (!desk.putItem(updated)) { warning.text = desk.problem; return }
        close()
        desk.notice(updated.title + "  →  " + D.unique(desk.owners,ownerId).title)
    }
    Field { id: titleBox; caption: "Название" }
    Label { text: "Владелец"; color: Theme.textMuted }
    ComboBox {
        Layout.fillWidth: true
        implicitHeight: 44
        model: sheet.desk.owners
        textRole: "title"
        currentIndex: sheet.desk.owners.findIndex(x => x.id === sheet.ownerId)
        onActivated: index => {
            sheet.ownerId = sheet.desk.owners[index].id
            sheet.containerId = ""
            slot.text = ""
            attuned.checked = false
        }
    }
    Label {
        visible: sheet.existing && sheet.ownerId !== sheet.record.owner
        text: "Владелец изменится у всего содержимого. Экипировка и настройка будут сняты."
        color: Theme.yellow
        Layout.fillWidth: true
        wrapMode: Text.Wrap
    }
    ComboBox {
        Layout.fillWidth: true
        implicitHeight: 44
        model: sheet.boxes
        textRole: "title"
        currentIndex: sheet.boxes.findIndex(x => x.id === sheet.containerId)
        onActivated: index => sheet.containerId = sheet.boxes[index].id
    }
    RowLayout {
        Layout.fillWidth: true
        Field { id: qty; caption: "Количество" }
        Field { id: weight; caption: "Вес одной, фнт" }
    }
    CheckBox { id: bag; text: "Контейнер" }
    Field { id: slot; visible: sheet.ownerId !== "party"; caption: "Слот экипировки"; hint: "Пусто — не надето" }
    CheckBox { id: attuned; visible: sheet.ownerId !== "party"; text: "Настроено" }
    RowLayout {
        Layout.fillWidth: true
        Field { id: leftBox; caption: "Заряды" }
        Field { id: maxBox; caption: "Максимум" }
    }
    Field { id: recovery; caption: "Условия восстановления" }
    AppTextArea {
        id: body
        Layout.fillWidth: true
        Layout.minimumHeight: 90
        textFormat: TextEdit.PlainText
        placeholderText: "Свойства и заметки"
    }
    Label { id: warning; visible: !!text; Layout.fillWidth: true; wrapMode: Text.Wrap; color: Theme.red }
    actionText: existing ? "Сохранить" : "Выдать"
    onSubmitted: submit()
    AppButton {
        visible: !!sheet.record.templateId && !!D.unique(sheet.desk.library,sheet.record.templateId)
        Layout.fillWidth: true
        text: "Исходная статья"
        onClicked: sheet.desk.inspect(D.unique(sheet.desk.library,sheet.record.templateId))
    }
    RowLayout {
        visible: sheet.existing
        Layout.fillWidth: true
        CheckBox { id: confirm; text: "Удалить вещь" }
        AppButton {
            enabled: confirm.checked
            Layout.fillWidth: true
            danger: true
            text: "Удалить"
            onClicked: {
                if (sheet.desk.removeItem(sheet.record.id)) sheet.close()
                else warning.text = sheet.desk.problem
            }
        }
    }
}
