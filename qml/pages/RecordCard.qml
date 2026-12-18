import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DndTracker
import "Domain.js" as D
import "Starter.js" as Starter

Panel {
    id: sheet
    required property var desk
    property var record: ({})
    property var history: []
    readonly property bool beast: record.kind === "beast"
    readonly property bool editable: !!D.unique(desk.state.records,record.id)
    readonly property bool file: record.kind === "note" || record.kind === "hero"
    heading: desk.labels[record.kind] || "Запись"
    fraction: small && !beast ? 0.69 : 0.86

    function start(r) {
        if (opened && record.id !== r.id) history = history.concat([record])
        else if (!opened) history = []
        record = r
        amount.value = 1
        result.text = ""
        resetScroll()
        open()
    }
    function previous() {
        const prev = history[history.length - 1]
        history = history.slice(0,-1)
        record = prev
        amount.value = 1
        result.text = ""
        resetScroll()
    }
    RowLayout {
        Layout.fillWidth: true
        AppButton { visible: sheet.history.length > 0; text: "←"; onClicked: sheet.previous() }
        Label {
            text: sheet.record.title || ""
            font.pixelSize: 24
            font.bold: true
            color: Theme.accent
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }
    Label {
        text: [sheet.record.category,sheet.record.edition,sheet.record.source,sheet.record.key].filter(Boolean).join("  ·  ")
        Layout.fillWidth: true
        color: Theme.textMuted
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }
    Label {
        visible: sheet.beast || sheet.record.kind === "hero"
        text: "HP  " + sheet.record.hp + "     КД  " + sheet.record.ac + (sheet.beast ? "     ПО  " + sheet.record.cr : "     Ур.  " + sheet.record.level)
        font.pixelSize: 18
        font.bold: true
        color: Theme.green
        Layout.fillWidth: true
        wrapMode: Text.Wrap
    }
    Label {
        visible: sheet.record.kind === "item"
        text: (sheet.record.weight || 0) + " фнт" + (sheet.record.bag ? "  ·  Контейнер" : "") +
              (sheet.record.max ? "  ·  Зарядов " + sheet.record.max : "") +
              (sheet.record.recovery ? "\n" + sheet.record.recovery : "")
        Layout.fillWidth: true
        color: Theme.yellow
        wrapMode: Text.Wrap
    }
    RowLayout {
        visible: sheet.beast
        Layout.fillWidth: true
        NumberSpinBox { id: amount; from: 1; to: 30; value: 1; Layout.preferredWidth: 130 }
        AppButton {
            Layout.fillWidth: true
            primary: true
            text: "В бой × " + amount.value
            onClicked: {
                if (Initiative.addCreatures(sheet.record,amount.value)) {
                    sheet.close()
                    sheet.desk.notice("В бою · " + sheet.record.title + " × " + amount.value)
                } else sheet.desk.notice("Не удалось добавить существо")
            }
        }
    }
    AppButton {
        visible: sheet.record.kind === "item"
        Layout.fillWidth: true
        primary: true
        text: "Выдать предмет"
        onClicked: { sheet.close(); sheet.desk.give(sheet.record,"") }
    }
    AppButton {
        visible: sheet.file
        Layout.fillWidth: true
        primary: true
        text: sheet.record.kind === "hero" ? "Открыть лист" : "Перейти к заметке"
        onClicked: { sheet.close(); sheet.desk.read(sheet.record) }
    }
    Label {
        visible: sheet.beast
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        lineHeight: 1.3
        text: [sheet.record.size,sheet.record.env,"Скорость " + sheet.record.speed,"Инициатива " + sheet.record.bonus].filter(Boolean).join(" · ") +
              "\n\nСИЛ / ЛОВ / ТЕЛ / ИНТ / МДР / ХАР\n" + sheet.record.stats +
              "\n" + [sheet.record.skills,sheet.record.traits,sheet.record.action].filter(Boolean).join("\n")
    }
    RowLayout {
        visible: sheet.beast
        Layout.fillWidth: true
        AppButton {
            Layout.fillWidth: true
            text: "Атака " + (sheet.record.hit >= 0 ? "+" : "") + sheet.record.hit
            onClicked: result.text = D.roll("1d20" + (sheet.record.hit >= 0 ? "+" : "") + sheet.record.hit)
        }
        AppButton {
            Layout.fillWidth: true
            text: "Урон " + sheet.record.dice
            onClicked: result.text = D.roll(sheet.record.dice)
        }
    }
    Label { id: result; visible: !!text; Layout.fillWidth: true; color: Theme.yellow; wrapMode: Text.Wrap; font.bold: true }
    Text {
        Layout.fillWidth: true
        baseUrl: Notes.mediaBase()
        text: D.display(sheet.desk.all,sheet.record.body,width-8)
        textFormat: Text.MarkdownText
        wrapMode: Text.Wrap
        color: Theme.text
        font.pixelSize: 16
        lineHeight: 1.26
        linkColor: Theme.sapphire
        onLinkActivated: link => sheet.desk.follow(link)
    }
    AppButton {
        visible: !sheet.file
        text: sheet.editable ? "Редактировать" : "Создать свою копию"
        Layout.fillWidth: true
        onClicked: {
            sheet.close()
            const draft = Object.assign({},sheet.record)
            if (!sheet.editable) draft.title += " · копия"
            sheet.desk.compose(draft)
        }
    }
    Repeater {
        model: sheet.record.id ? D.backlinks(sheet.desk.all,sheet.record.id) : []
        AppButton {
            required property var modelData
            Layout.fillWidth: true
            text: "↳  " + modelData.title
            onClicked: sheet.desk.inspect(modelData)
        }
    }
    Label {
        visible: String(sheet.record.source || "").startsWith("SRD")
        Layout.fillWidth: true
        text: Starter.license
        font.pixelSize: 11
        color: Theme.textMuted
        wrapMode: Text.Wrap
    }
}
