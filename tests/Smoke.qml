import QtQuick
import DndTracker

Main {
    width: 360
    height: 760
    function locate(node,name) {
        if (node.objectName === name) return node
        for (let i=0; i<node.children.length; ++i) {
            const child = node.children[i]
            const found = locate(child,name)
            if (found) return found
        }
        return null
    }
    function exercise() {
        const campaign = locate(contentItem,"campaign")
        const notesPage = locate(contentItem,"notes")
        const catalog = locate(contentItem,"catalog")
        const inventory = locate(contentItem,"pack")
        const contentStack = locate(contentItem,"sheetStack")
        if (!campaign.ready || campaign.heroes.length !== 1) return "profile"
        const hero = campaign.heroes[0]
        const note = campaign.files.find(x => x.kind === "note")
        if (!note || !notesPage.openNote(note.key,note.title)) return "note"
        if (!Notes.renameAt(0,"Renamed")) return "rename"
        if (!campaign.files.some(x => x.id === note.id && x.key === "Renamed.md")) return "reference"
        if (!navigate(3)) return "navigate"
        catalog.select("beast")
        const owl = campaign.library.find(x => x.id === "demo-owl")
        if (!Initiative.addCreatures(owl,3)) return "encounter"
        campaign.inspect(owl)
        if (!navigate(4)) return "pack"
        inventory.select(hero.id)
        const item = {id:"test-item",title:"Test",owner:hero.id,kind:"item",qty:1,left:0,max:0,weight:0.5}
        if (!campaign.putItem(item) || inventory.weight !== 0.5) return "inventory"
        if (!campaign.searchIndex.some(x => x.kind === "owned" && x.title === "Test")) return "search"
        if (!campaign.putItem(Object.assign({},item,{owner:"party"})) || inventory.weight !== 0) return "transfer"
        if (!campaign.putRecord({id:"home",kind:"rule",title:"Home",edition:"2024",body:"[[Test]]"})) return "record"
        showCharacter(hero.filePath)
        if (contentStack.depth !== 2) return "sheet"
        return "ok"
    }
}
