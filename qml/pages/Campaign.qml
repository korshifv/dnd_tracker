import QtQuick
import DndTracker
import "Domain.js" as D
import "Starter.js" as Starter

Item {
    id: root
    property var state: ({version:1,records:[],inventory:[],refs:[]})
    property var files: []
    readonly property var starter: Starter.entries()
    readonly property var library: state.records.concat(starter)
    readonly property var heroes: files.filter(x => x.kind === "hero")
    readonly property var owners: [{id:"party",title:"Общий сундук"}].concat(heroes)
    readonly property var all: files.concat(library)
    readonly property var searchIndex: all.concat(state.inventory.map(x => Object.assign({},x,{
        kind:"owned",category:(D.unique(owners,x.owner) || {}).title,edition:"× " + x.qty
    })))
    readonly property var labels: ({owned:"Вещи",rule:"Правила",beast:"Бестиарий",item:"Предметы",spell:"Заклинания",note:"Заметки",hero:"Персонажи"})
    readonly property var kinds: ["rule","beast","item","spell"]
    readonly property var editions: ["Домашнее","2014","2024"]
    property bool ready: false
    property string problem: ""
    signal notice(string message)
    signal inspect(var entry)
    signal compose(var entry)
    signal choose(string query)
    signal give(var entry, string owner)
    signal openNote(string path, string title)
    signal openHero(string path)
    signal showPack(string owner)

    function fail(msg) {
        problem = msg
        notice(msg)
        return false
    }

    function save(next) {
        if (!ready) return fail("Кампания открыта только для чтения")
        const error = D.check(next)
        if (error) return fail(error)
        if (!Vault.write(JSON.stringify(next))) return false
        state = next
        problem = ""
        return true
    }

    function sync(heroesOnly) {
        const base = D.copy(state)
        const notes = heroesOnly ? files.filter(x => x.kind === "note") : Array.from(Notes.documents())
        const docs = notes.concat(Array.from(Characters.documents()))
        const result = D.reconcile(base,docs,() => Vault.newId())
        if (JSON.stringify(result.state.refs) !== JSON.stringify(state.refs)) {
            if (!save(result.state)) return
        }
        files = result.files
    }
    function noteChanged(path,body) {
        files = files.map(x => x.kind === "note" && x.key === path ? Object.assign({},x,{body:body}) : x)
    }
    function follow(url) {
        if (!url.startsWith("wiki:")) return
        let token
        try { token = decodeURIComponent(url.slice(5)) } catch(e) { return }
        const rows = D.targets(all,token)
        if (rows.length === 1) inspect(rows[0])
        else {
            notice(rows.length ? "Уточните ссылку" : "Запись не найдена")
            choose(token.split("|@")[0])
        }
    }
    function read(row) {
        if (row.kind === "note") openNote(row.key,row.title)
        else if (row.kind === "hero") openHero(row.filePath)
        else inspect(row)
    }
    function packOwner(path) {
        const hero = heroes.find(h => h.filePath === path)
        if (hero) showPack(hero.id)
        else notice("Персонаж не найден")
    }
    function putRecord(record) {
        const next = D.copy(state)
        const old = D.unique(next.records,record.id)
        if (old) Object.assign(old,record)
        else next.records.unshift(record)
        return save(next)
    }
    function putItem(item) { return save(D.putItem(state,item)) }
    function removeItem(id) {
        if (state.inventory.some(x => x.parent === id)) return fail("Сначала разгрузите контейнер")
        const next = D.copy(state)
        next.inventory = next.inventory.filter(x => x.id !== id)
        return save(next)
    }

    function initialize() {
        const raw = Vault.read()
        if (!raw) return
        const data = JSON.parse(raw)
        const error = D.check(data)
        if (error) { fail(error); return }
        state = data
        ready = true
        sync()
    }

    Connections {
        target: Vault
        function onOperationFailed(message) { root.fail(message) }
    }
    Connections {
        target: Notes
        function onModelReset() { if (root.ready) root.sync() }
        function onPathChanged(from,to) {
            // The filesystem has moved, but the model still contains its previous rows.
            const next = D.copy(root.state)
            for (const r of next.refs)
                if (r.kind === "note" && (r.key === from || r.key.startsWith(from+"/")))
                    r.key = to + r.key.slice(from.length)
            if (root.ready) root.save(next)
        }
    }
    Connections {
        target: Characters
        function onModelReset() { if (root.ready) root.sync(true) }
        function onRowsRemoved() { if (root.ready) root.sync(true) }
    }
}
