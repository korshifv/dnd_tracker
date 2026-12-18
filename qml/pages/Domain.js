// Pure transformations. No mutation of the committed profile on validation or I/O failure.
function copy(value) { return JSON.parse(JSON.stringify(value)) }

function unique(rows, id) { return rows.find(x => x.id === id) }
function whole(n, min, max) { return typeof n === "number" && Math.floor(n) === n && n >= min && n <= max }

function checkRecord(r) {
    if (!r || ["beast","item","rule","spell"].indexOf(r.kind) < 0 ||
            !String(r.title || "").trim()) return "Укажите название и раздел"
    if (r.kind === "beast" && (!whole(r.hp,1,9999) || !whole(r.ac,0,99)
            || !whole(r.bonus,-50,50) || !whole(r.hit,-50,50) || !dice(r.dice)))
        return "Проверьте параметры существа и бросок вида 2d6+3"
    if (r.kind === "item" && (!Number.isFinite(r.weight) || r.weight < 0 || r.weight > 100000 ||
            !whole(r.max,0,9999))) return "Проверьте вес и число зарядов"
    return ""
}

function check(state) {
    if (!state || state.version !== 1 || !Array.isArray(state.records) ||
            !Array.isArray(state.inventory) || !Array.isArray(state.refs)) return "Неизвестный формат кампании"
    const ids = {}
    for (const x of state.records.concat(state.inventory,state.refs)) {
        if (!x || typeof x.id !== "string" || !/^[a-zA-Z0-9-]+$/.test(x.id) || ids[x.id])
            return "Повреждены идентификаторы"
        ids[x.id] = true
    }
    const owners = {party:true}
    for (const ref of state.refs) {
        if (!ref.key || (ref.kind !== "note" && ref.kind !== "hero")) return "Неверная ссылка"
        if (ref.kind === "hero") owners[ref.id] = true
    }
    for (const r of state.records) {
        const warning = checkRecord(r)
        if (warning) return warning
    }
    const worn = {}
    const counts = {}
    const rows = state.inventory
    const index = {}
    for (const row of rows) index[row.id] = row
    for (const row of rows) {
        const warning = checkRecord(row)
        if (warning) return warning
        if (row.kind !== "item" || !owners[row.owner] || !whole(row.qty,1,9999) ||
                !whole(row.left,0,row.max)) return "Проверьте количество, заряды и владельца"
        if ((row.bag || row.max || row.slot || row.attuned) && row.qty !== 1)
            return "Контейнеры, заряженные и надетые предметы хранятся по одному"
        if ((row.slot || row.attuned) && row.owner === "party") return "Сначала передайте вещь герою"
        if (row.slot) {
            if (row.parent) return "Достаньте предмет из контейнера перед экипировкой"
            const slot = row.owner + "/" + row.slot.trim().toLowerCase()
            if (worn[slot]) return "Слот уже занят — " + worn[slot]
            worn[slot] = row.title
        }
        if (row.attuned) {
            counts[row.owner] = (counts[row.owner] || 0) + 1
            if (counts[row.owner] > 3) return "У героя уже три настроенных предмета"
        }
        let current = row
        for (let depth = 0; current.parent; ++depth) {
            current = index[current.parent]
            if (!current || !current.bag || current.owner !== row.owner)
                return "Проверьте содержимое контейнера и владельца"
            if (current === row || depth >= rows.length) return "Контейнер нельзя вложить в себя"
        }
    }
    return ""
}

function descendants(rows,id) {
    let queue = [id]
    for (let i=0; i<queue.length; ++i)
        for (const x of rows)
            if (x.parent === queue[i] && queue.indexOf(x.id) < 0) queue.push(x.id)
    return queue
}

function putItem(state, item) {
    const next = copy(state)
    const old = unique(next.inventory,item.id)
    if (!old) next.inventory.push(copy(item))
    else {
        if (old.owner !== item.owner) {
            const ids = descendants(next.inventory,item.id)
            for (const child of next.inventory) if (ids.indexOf(child.id) >= 0) {
                child.owner = item.owner
                child.slot = ""
                child.attuned = false
            }
        }
        Object.assign(old,item)
    }
    return next
}

function reconcile(state, documents, uuid) {
    const next = copy(state)
    const refs = []
    const files = []
    for (const doc of documents) {
        const ref = state.refs.find(r => r.kind === doc.kind && r.key === doc.key)
                    || {id:uuid(),kind:doc.kind,key:doc.key}
        refs.push(ref)
        files.push(Object.assign({},doc,{id:ref.id}))
    }
    // A removed character cannot silently give a future import their inventory.
    for (const row of next.inventory) if (row.owner !== "party" && !unique(refs,row.owner)) {
        row.owner = "party"
        row.slot = ""
        row.attuned = false
    }
    next.refs = refs
    return {state:next, files:files}
}

function dice(expr) {
    const m = /^(\d{1,2})[dдк](\d{1,3})([+-]\d{1,3})?$/.exec(String(expr).toLowerCase().replace(/\s/g,""))
    if (!m || +m[1] < 1 || +m[1] > 50 || +m[2] < 2) return null
    return [+m[1],+m[2],Number(m[3] || 0)]
}

function roll(expr) {
    const spec = dice(expr)
    if (!spec) return "Неверная формула"
    const rolls = []
    let total = spec[2]
    for (let i = 0; i < spec[0]; ++i) {
        const n = Math.floor(Math.random() * spec[1]) + 1
        rolls.push(n)
        total += n
    }
    return expr + "   →   " + total + "   [" + rolls.join(", ") + "]"
}

function tag(row) {
    return "[[" + row.title.replace(/[\[\]|\n]/g," ") + "|@" + row.id + "]]"
}
function targets(rows, token) {
    const parts = token.split("|@")
    if (parts.length > 1) return rows.filter(x => x.id === parts[parts.length-1])
    const name = token.trim().toLowerCase()
    return rows.filter(x => x.title.toLowerCase() === name)
}

// Pin unambiguous human links on save. Keep unrelated Markdown and unresolved tokens intact.
function pin(rows, text, previous) {
    const aliases = {}
    String(previous || "").replace(/\[\[([^\]\n]+)\]\]/g,function(all,token) {
        const parts = token.split("|@")
        if (parts.length === 2) {
            const key = "@"+parts[0]
            aliases[key] = aliases[key] === undefined || aliases[key] === parts[1] ? parts[1] : ""
        }
        return all
    })
    return String(text || "").replace(/\[\[([^\]\n]+)\]\]/g,function(all,token) {
        if (token.indexOf("|@") >= 0) return all
        const bound = aliases["@"+token]
        if (bound) return "[[" + token + "|@" + bound + "]]"
        const found = targets(rows,token)
        return found.length === 1 ? tag(found[0]) : all
    })
}
function readable(rows, text) {
    return String(text || "").replace(/\[\[([^\]\n]+)\]\]/g,function(all,token) {
        if (token.indexOf("|@") < 0) return all
        const found = targets(rows,token)
        if (found.length !== 1 || targets(rows,found[0].title).length !== 1) return all
        return "[[" + found[0].title + "]]"
    })
}

function render(rows, text) {
    return String(text || "").replace(/\[\[([^\]\n]+)\]\]/g, function(all,token) {
        const found = targets(rows,token)
        const label = found.length === 1 ? found[0].title : token.split("|@")[0]
        const safe = label.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;")
        return '<a href="wiki:' + encodeURIComponent(token) + '" style="color: #89dceb;">' + safe + '</a>'
    })
}

function links(rows, text) {
    const found = []
    String(text || "").replace(/\[\[([^\]\n]+)\]\]/g,function(all,token) {
        const choices = targets(rows,token)
        if (choices.length === 1 && !unique(found,choices[0].id)) found.push(choices[0])
        return all
    })
    return found
}
function backlinks(rows, id) {
    return rows.filter(r => r.id !== id && r.body && !!unique(links(rows,r.body),id))
}
function search(rows, query) {
    const words = query.toLowerCase().trim().split(/\s+/)
    return rows.filter(r => {
        const haystack = [r.title,r.body,r.key,r.source,r.category,r.env,r.size,r.edition,r.cr,r.speed,
                          r.skills,r.action,r.traits,r.recovery,r.slot].join(" ").toLowerCase()
        return words.every(w => haystack.indexOf(w) >= 0)
    })
}

// A suggested conversion only. Never mark the original export as consumed.
function equipment(details) {
    const lines = String(details.equipment || "").split(/\r?\n/)
    for (const section of (details.sections || [])) {
        if (section.key === "items" || (!section.key && section.title === "Предметы"))
            lines.push(...String(section.body || "").split(/\r?\n/))
    }
    const result = []
    for (let raw of lines) {
        raw = raw.trim().replace(/^[-•*]\s+/,"")
        if (!raw) continue
        const first = /^(\d{1,4})\s+(.+)$/.exec(raw)
        const last = /^(.+?)\s+(\d{1,4})\s*шт\.?$/i.exec(raw)
        const qty = first ? +first[1] : last ? +last[2] : 1
        const title = first ? first[2] : last ? last[1] : raw
        result.push({title:title,qty:qty || 1,raw:raw})
    }
    return result
}

function display(rows, text, width) {
    // Keep imported cards offline. Only embedded copies from the local media folder are displayed.
    const local = String(text || "").replace(/<img\b[^>]*>/gi,"")
        .replace(/!\[([^\]\n]*)\]\((?!((?:\.\.\/)*\.assets\/[a-f0-9-]+\.(?:png|jpeg|webp)\)))[^)\n]*\)/gi,"$1")
    return render(rows,local).replace(/!\[[^\]\n]*\]\((?:\.\.\/)*\.assets\/([a-f0-9-]+\.(?:png|jpeg|webp))\)/gi,
        function(all, file) {
            return '<img src=".assets/' + file + '" width="' + Math.max(40,Math.floor(width)) + '" />'
        })
}

// Import is additive. IDs in an existing campaign never change meaning.
function collection(raw, existing) {
    const parsed = JSON.parse(raw)
    if (!parsed || parsed.format !== "dnd-tracker-catalog-1" ||
            !Array.isArray(parsed.records) || !parsed.records.length || parsed.records.length > 5000)
        throw new Error("Ожидается сборник трекера с 1–5000 записями")
    const known = {}
    for (const row of existing) known[row.id] = true
    const accepted = []
    let skipped = 0
    for (const r of parsed.records) {
        if (!r || typeof r.id !== "string" || !/^[a-zA-Z0-9-]+$/.test(r.id) ||
            typeof r.title !== "string" || checkRecord(r) ||
            ["Домашнее","2014","2024"].indexOf(r.edition) < 0)
            throw new Error("Некорректная запись в сборнике")
        if (known[r.id]) { ++skipped; continue }
        const item = {id:r.id,kind:r.kind,edition:r.edition,title:r.title.trim()}
        for (const key of ["body","source","category","env","speed","action","stats","traits","skills","size","cr","recovery"]) {
            if (r[key] !== undefined && typeof r[key] !== "string") throw new Error("Неверное поле " + key)
            if (r[key] !== undefined) item[key] = r[key]
        }
        if (r.kind === "beast") Object.assign(item,{hp:r.hp,ac:r.ac,bonus:r.bonus,hit:r.hit,dice:String(r.dice)})
        if (r.kind === "item") Object.assign(item,{weight:r.weight,max:r.max,bag:r.bag === true})
        known[r.id] = true
        accepted.push(item)
    }
    return {accepted:accepted,skipped:skipped}
}
