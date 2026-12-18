#include "SheetCodec.h"
#include "CharacterDocument.h"
#include "JsonUtils.h"

#include <QJsonArray>
#include <QUuid>
#include <QHash>

namespace {
QString namedValue(const QJsonObject &object) {
    static const QStringList keys = {
        QStringLiteral("spellName"),
        QStringLiteral("name"),
        QStringLiteral("label"),
        QStringLiteral("title"),
        QStringLiteral("text"),
        QStringLiteral("value")
    };

    for (const QString &key : keys) {
        const QJsonValue value = object.value(key);
        if (value.isString() && !value.toString().trimmed().isEmpty())
            return value.toString();
    }
    return {};
}

QString nodeText(const QJsonValue &value) {
    if (value.isString())
        return value.toString();

    if (value.isArray()) {
        QString text;
        for (const QJsonValue &child : value.toArray())
            text += nodeText(child);
        return text;
    }

    if (!value.isObject())
        return {};

    const QJsonObject node = value.toObject();
    if (node.value(QStringLiteral("type")).toString() == QStringLiteral("text"))
        return node.value(QStringLiteral("text")).toString();

    QString text;
    for (const QJsonValue &child : node.value(QStringLiteral("content")).toArray())
        text += nodeText(child);
    if (!text.trimmed().isEmpty())
        return text;

    // LSS may keep interactive/rich nodes as attrs instead of ordinary
    // TipTap text children. Prefer human-readable spell-ish fields and never
    // expose opaque ids as visible sheet text.
    const QString fromAttrs = namedValue(node.value(QStringLiteral("attrs")).toObject());
    if (!fromAttrs.isEmpty())
        return fromAttrs;

    return namedValue(node);
}

QVariantList jsonBoolArrayToVariant(const QJsonArray &array, int minimumSize = 0) {
    QVariantList out;
    for (const QJsonValue &value : array)
        out.append(value.toBool());
    while (out.size() < minimumSize)
        out.append(false);
    return out;
}

QJsonArray variantBoolArray(const QVariant &value, int minimumSize = 0) {
    QJsonArray out;
    const QVariantList list = value.toList();
    for (const QVariant &item : list)
        out.append(item.toBool());
    while (out.size() < minimumSize)
        out.append(false);
    return out;
}

QString wrappedString(const QJsonObject &obj, const QString &key) {
    const QJsonValue value = obj.value(key);
    if (value.isString())
        return value.toString();
    if (value.isObject())
        return value.toObject().value("value").toString();
    return {};
}

// Retain the shape and metadata of LSS fields. New fields use the LSS wrapper.
void writeField(QJsonObject &obj, const QString &key, const QVariant &value) {
    const QJsonValue old = obj.value(key);
    const QJsonValue next = QJsonValue::fromVariant(value);
    if (!old.isObject() && !old.isUndefined()) {
        obj[key] = next;
        return;
    }
    auto field = old.toObject();
    field["value"] = next;
    obj[key] = field;
}

QString tipTapToPlain(QJsonValue v) {
    while (v.isObject()) {
        const auto obj = v.toObject();
        if (obj.contains("value")) v = obj.value("value");
        else if (obj.contains("data")) v = obj.value("data");
        else break;
    }
    if (v.isString()) return v.toString();
    const auto nodes = v.isArray() ? v.toArray() : v.toObject().value("content").toArray();
    if (nodes.isEmpty()) return nodeText(v);
    QStringList lines;
    for (const auto &node : nodes) lines.append(nodeText(node));
    return lines.join('\n');
}

// Reuse untouched paragraphs, including links, marks and custom spell nodes.
// Prefer matching positions, then match moved lines without reusing a node twice.
QJsonArray editLines(const QJsonArray &old, const QString &plain) {
    const auto lines = plain.split('\n');
    QHash<QString, QList<int>> remaining;
    for (int i = 0; i < old.size(); ++i) {
        const QString label = nodeText(old.at(i));
        if (i >= lines.size() || lines.at(i) != label) remaining[label].append(i);
    }
    QJsonArray result;
    for (int i = 0; i < lines.size(); ++i) {
        const QString line = lines.at(i);
        if (i < old.size() && nodeText(old.at(i)) == line) {
            result.append(old.at(i));
        } else if (!remaining[line].isEmpty()) {
            result.append(old.at(remaining[line].takeFirst()));
        } else {
            QJsonArray content;
            if (!line.isEmpty())
                content.append(QJsonObject{{"type","text"}, {"text",line}});
            result.append(QJsonObject{{"type","paragraph"}, {"content",content}});
        }
    }
    return result;
}

QJsonValue editText(const QJsonValue &old, const QString &plain) {
    if (tipTapToPlain(old) == plain) return old;
    if (old.isString()) return plain;
    if (old.isArray()) return editLines(old.toArray(), plain);
    auto obj = old.toObject();
    for (const QString &key : {"value", "data"}) {
        if (!obj.contains(key)) continue;
        obj[key] = editText(obj.value(key), plain);
        return obj;
    }
    if (obj.contains("content")) {
        obj["content"] = editLines(obj.value("content").toArray(), plain);
        return obj;
    }
    const QJsonObject doc{{"type","doc"}, {"content",editLines({}, plain)}};
    return QJsonObject{{"value", QJsonObject{{"data",doc}}}};
}

const QStringList coinKeys{"cp","sp","ep","gp","pp"};
const QStringList bioKeys{"age","height","weight","eyes","skin","hair"};
const QMap<QString, QString> classicTexts{
    {"proficienciesLanguages","prof"}, {"alliesOrganizations","allies"},
    {"backstory","background"}, {"additionalFeatures","features"},
    {"appearance","appearance"}, {"treasure","treasure"}
};

QVariantMap classicFields(const QJsonObject &data) {
    auto out = data.value("dndTrackerClassic").toObject().toVariantMap();
    // Older versions wrote placeholders to the extension even on a simple
    // view switch. Only fall back to those fields when LSS has no native key.
    const auto text = data.value("text").toObject();
    for (const auto &key : coinKeys)
        if (data.value("coins").toObject().contains(key)) out[key] = JsonUtils::safeGetInt(data, {"coins",key});
    for (const auto &key : bioKeys)
        if (data.value("subInfo").toObject().contains(key)) out[key] = JsonUtils::safeGetString(data, {"subInfo",key});
    for (auto it = classicTexts.cbegin(); it != classicTexts.cend(); ++it)
        if (text.contains(it.value())) out[it.key()] = tipTapToPlain(text.value(it.value()));
    return out;
}

void patchClassic(QJsonObject &data, const QVariantMap &changes) {
    const auto previous = classicFields(data);
    auto local = data.value("dndTrackerClassic").toObject();
    for (auto it = changes.cbegin(); it != changes.cend(); ++it) {
        const auto key = it.key();
        const auto value = it.value();
        if (previous.value(key) == value) continue;
        QString section;
        QString field = key;
        if (coinKeys.contains(key)) section = "coins";
        else if (bioKeys.contains(key)) section = "subInfo";
        else if (classicTexts.contains(key)) {
            section = "text";
            field = classicTexts.value(key);
        } else {
            local[key] = QJsonValue::fromVariant(value);
            continue;
        }
        auto obj = data.value(section).toObject();
        if (section == "text") obj[field] = editText(obj.value(field), value.toString());
        else {
            bool ok = false;
            const int n = value.toString().toInt(&ok);
            const bool numeric = section == "coins" || key == "age";
            writeField(obj, field, numeric && ok ? QVariant(n) : value);
        }
        data[section] = obj;
        local.remove(key);
    }
    if (!local.isEmpty() || data.contains("dndTrackerClassic")) data["dndTrackerClassic"] = local;
}

QString slotKey(int level, int slot) {
    return QString("level-%1-slot-%2").arg(level).arg(slot);
}

QJsonArray mergeWeapons(const QJsonArray &original, const QVariantList &entries) {
    QJsonArray result;
    for (const auto &entry : entries) {
        const auto item = entry.toMap();
        const auto id = item.value("id").toString();
        QJsonObject weapon;
        if (!id.isEmpty()) {
            for (const auto &old : original) {
                if (old.toObject().value("id").toString() == id) {
                    weapon = old.toObject();
                    break;
                }
            }
        } else if (item.contains("sourceIndex")) {
            const auto old = original.at(item.value("sourceIndex").toInt()).toObject();
            if (old.value("id").toString().isEmpty()) weapon = old;
        }
        const bool fresh = weapon.isEmpty();
        if (fresh) weapon["id"] = "weapon-" + QUuid::createUuid().toString(QUuid::WithoutBraces);
        for (const QString &key : {"name","damage","notes"}) {
            const QString field = key == "damage" ? QString("dmg") : key;
            if (item.contains(key) && item.value(key).toString() != JsonUtils::safeGetString(weapon,{field}))
                writeField(weapon, field, item.value(key));
        }
        if (item.value("magicBonus").toInt() != JsonUtils::safeGetInt(weapon, {"modBonus"}))
            writeField(weapon, "modBonus", item.value("magicBonus").toInt());
        if (fresh || item.value("ability").toString() != weapon.value("ability").toString("str"))
            weapon["ability"] = item.value("ability","str").toString();
        if (fresh || item.value("isProf").toBool() != weapon.value("isProf").toBool(true))
            weapon["isProf"] = item.value("isProf",true).toBool();
        result.append(weapon);
    }
    return result;
}

}

QVariantMap SheetCodec::fields(const CharacterDocument &document) {
    const QJsonObject data = document.getData();
    const QJsonObject stats = data.value("stats").toObject();
    QVariantMap out;
    out["filePath"] = document.getFilePath();
    out["name"] = document.getName();
    out["charClass"] = JsonUtils::safeGetString(data, {"info", "charClass"});
    out["subclass"] = JsonUtils::safeGetString(data, {"info", "charSubclass"});
    out["race"] = JsonUtils::safeGetString(data, {"info", "race"});
    out["background"] = JsonUtils::safeGetString(data, {"info", "background"});
    out["alignment"] = JsonUtils::safeGetString(data, {"info", "alignment"});
    out["playerName"] = JsonUtils::safeGetString(data, {"info", "playerName"});
    out["experience"] = JsonUtils::safeGetString(data, {"info", "experience"});
    out["level"] = JsonUtils::safeGetInt(data, {"info", "level"}, 1);
    out["hp"] = document.getHp();
    out["hpMax"] = document.getHpMax();
    out["hpTemp"] = document.getHpTemp();
    out["armorClass"] = document.getArmorClass();
    out["initiative"] = document.getInitiative();
    out["speed"] = JsonUtils::safeGetString(data, {"vitality", "speed"});
    out["hitDie"] = JsonUtils::safeGetString(data, {"vitality", "hit-die"});
    out["passivePerceptionOverride"] = JsonUtils::safeGetInt(
        data, {"skills", "perception", "customPassive"},
        JsonUtils::safeGetInt(data, {"vitality", "passive-perception"}, -1));
    out["proficiency"] = data.value("proficiency").toInt(2);
    out["inspiration"] = data.value("inspiration").toBool(false);

    for (const QString &key : {"str", "dex", "con", "int", "wis", "cha"})
        out[key] = JsonUtils::safeGetInt(stats, {key, "score"}, 10);

    QVariantMap saves;
    const QJsonObject savesJson = data.value("saves").toObject();
    for (const QString &key : {"str", "dex", "con", "int", "wis", "cha"})
        saves[key] = savesJson.value(key).toObject().value("isProf").toBool(false);
    out["saves"] = saves;

    QVariantList skills;
    const QJsonObject skillsJson = data.value("skills").toObject();
    QStringList skillKeys = skillsJson.keys();
    skillKeys.sort(Qt::CaseInsensitive);
    for (const QString &key : skillKeys) {
        const QJsonObject skill = skillsJson.value(key).toObject();
        QVariantMap item;
        item["key"] = key;
        item["label"] = skill.value("label").toString(key);
        item["baseStat"] = skill.value("baseStat").toString();
        item["profLevel"] = JsonUtils::safeGetInt(skill, {"isProf"}, skill.value("isProf").toBool() ? 1 : 0);
        skills.append(item);
    }
    out["skills"] = skills;

    const QJsonObject deathSaves = data.value("deathSaves").toObject();
    out["deathSuccess"] = jsonBoolArrayToVariant(deathSaves.value("success").toArray(), 3);
    out["deathFail"] = jsonBoolArrayToVariant(deathSaves.value("fail").toArray(), 3);

    const auto vitality = data.value("vitality").toObject();
    for (const QString &field : {"deathSuccess", "deathFail"}) {
        const QString countKey = field == "deathSuccess" ? "deathSuccesses" : "deathFails";
        const QString side = field == "deathSuccess" ? "success" : "fail";
        if (deathSaves.contains(side)) continue;
        QVariantList marks;
        for (int i = 0; i < 3; ++i)
            marks.append(JsonUtils::safeGetBool(vitality, {field + "_" + QString::number(i)},
                                                i < vitality.value(countKey).toInt()));
        out[field] = marks;
    }

    const QJsonObject text = data.value("text").toObject();
    out["personality"] = tipTapToPlain(text.value("personality"));
    out["ideals"] = tipTapToPlain(text.value("ideals"));
    out["bonds"] = tipTapToPlain(text.value("bonds"));
    out["flaws"] = tipTapToPlain(text.value("flaws"));
    out["features"] = tipTapToPlain(text.value("traits"));
    out["equipment"] = tipTapToPlain(text.value("equipment"));

    QVariantList sections;
    for (const auto &key : text.keys()) {
        if (!key.startsWith("notes-") && key != "items") continue;
        const QString body = tipTapToPlain(text.value(key));
        if (body.trimmed().isEmpty()) continue;
        QString label = text.value(key).toObject().value("customLabel").toString();
        if (label.isEmpty()) label = key == "items" ? "Предметы" : "Заметки " + key.mid(6);
        sections.append(QVariantMap{{"key", key}, {"title", label}, {"body", body}});
    }
    out["sections"] = sections;
    out["classic"] = classicFields(data);
    QVariantList weapons;
    for (const QJsonValue &value : data.value("weaponsList").toArray()) {
        const QJsonObject weapon = value.toObject();
        QVariantMap item;
        item["id"] = weapon.value("id").toString();
        item["sourceIndex"] = weapons.size();
        item["name"] = JsonUtils::safeGetString(weapon, {"name"});
        item["damage"] = JsonUtils::safeGetString(weapon, {"dmg"});
        item["ability"] = weapon.value("ability").toString("str");
        item["isProf"] = weapon.value("isProf").toBool(true);
        item["magicBonus"] = JsonUtils::safeGetInt(weapon, {"modBonus"});
        item["notes"] = wrappedString(weapon, "notes");
        weapons.append(item);
    }
    out["weapons"] = weapons;

    out["casterClass"] = JsonUtils::safeGetString(data, {"casterClass"});
    QString spellAbility = wrappedString(data, "spellAbility");
    if (spellAbility.isEmpty())
        spellAbility = JsonUtils::safeGetString(data, {"spellsInfo", "base", "code"}, "int");
    out["spellAbility"] = spellAbility;

    const QJsonObject spells = data.value("spells").toObject();
    QVariantList slotCounts;
    QVariantList expendedSlots;
    const QJsonArray expendedJson = spells.value("expendedSlots").toArray();
    QVariantList spellTexts;
    for (int level = 0; level <= 9; ++level) {
        if (level == 0)
            slotCounts.append(0);
        else
            slotCounts.append(JsonUtils::safeGetInt(spells, {QString("slots-%1").arg(level)}));
        QVariantList spent = jsonBoolArrayToVariant(level < expendedJson.size()
            ? expendedJson.at(level).toArray() : QJsonArray{});
        const int count = qBound(0, slotCounts.last().toInt(), 99);
        for (int slot = 0; slot < count; ++slot) {
            const QString key = slotKey(level, slot);
            const bool previous = spent.value(slot).toBool();
            const bool checked = JsonUtils::safeGetBool(spells, {key, "isChecked"}, previous);
            if (slot < spent.size()) spent[slot] = checked;
            else spent.append(checked);
        }
        expendedSlots.append(QVariant::fromValue(spent));
        spellTexts.append(tipTapToPlain(text.value(QString("spells-level-%1").arg(level))));
    }
    out["spellSlots"] = slotCounts;
    out["expendedSlots"] = expendedSlots;
    out["spellTexts"] = spellTexts;

    return out;
}

QJsonObject SheetCodec::merge(const CharacterDocument &document, const QVariantMap &changes) {
    auto data = document.getData();
    const auto before = fields(document);
    // Compare JSON values to avoid treating QML doubles and C++ ints as edits.
    auto changed = [&](const QString &key) {
        return changes.contains(key)
            && QJsonValue::fromVariant(changes.value(key)) != QJsonValue::fromVariant(before.value(key));
    };
    for (const QString &key : {"name","casterClass"})
        if (changed(key)) writeField(data, key, changes.value(key));
    if (changed("proficiency")) data["proficiency"] = changes.value("proficiency").toInt();
    if (changed("inspiration")) data["inspiration"] = changes.value("inspiration").toBool();

    const QMap<QString, QString> infoKeys{
        {"charClass","charClass"}, {"subclass","charSubclass"}, {"race","race"},
        {"background","background"}, {"alignment","alignment"}, {"playerName","playerName"},
        {"experience","experience"}, {"level","level"}
    };
    const QMap<QString, QString> vitalityKeys{
        {"hp","hp-current"}, {"hpMax","hp-max"}, {"hpTemp","hp-temp"},
        {"armorClass","ac"}, {"speed","speed"}, {"hitDie","hit-die"}
    };
    auto patch = [&](const QString &section, const QMap<QString,QString> &keys) {
        auto obj = data.value(section).toObject();
        for (auto it = keys.cbegin(); it != keys.cend(); ++it) {
            if (!changed(it.key())) continue;
            writeField(obj, it.value(), changes.value(it.key()));
            data[section] = obj;
        }
    };
    patch("info", infoKeys);
    patch("vitality", vitalityKeys);

    auto stats = data.value("stats").toObject();
    for (const QString &key : {"str","dex","con","int","wis","cha"}) {
        if (!changed(key)) continue;
        auto stat = stats.value(key).toObject();
        stat["score"] = changes.value(key).toInt();
        stats[key] = stat;
        data["stats"] = stats;
    }
    if (changed("saves")) {
        auto saves = data.value("saves").toObject();
        const auto values = changes.value("saves").toMap();
        for (auto it = values.cbegin(); it != values.cend(); ++it) {
            auto save = saves.value(it.key()).toObject();
            if (save.value("isProf").toBool() == it.value().toBool()) continue;
            save["isProf"] = it.value().toBool();
            saves[it.key()] = save;
        }
        data["saves"] = saves;
    }
    auto skills = data.value("skills").toObject();
    if (changed("skills")) {
        for (const auto &entry : changes.value("skills").toList()) {
            const auto item = entry.toMap();
            const auto key = item.value("key").toString();
            if (key.isEmpty()) continue;
            auto skill = skills.value(key).toObject();
            const int level = item.value("profLevel").toInt();
            if (level == JsonUtils::safeGetInt(skill, {"isProf"}, skill.value("isProf").toBool() ? 1 : 0)) continue;
            skill["isProf"] = level;
            skills[key] = skill;
        }
        data["skills"] = skills;
    }
    auto vitality = data.value("vitality").toObject();
    if (changed("passivePerceptionOverride")) {
        const int n = changes.value("passivePerceptionOverride").toInt();
        auto perception = skills.value("perception").toObject();
        if (n < 0) perception.remove("customPassive");
        else perception["customPassive"] = n;
        skills["perception"] = perception;
        data["skills"] = skills;
        if (vitality.contains("passive-perception")) {
            writeField(vitality, "passive-perception", n);
            data["vitality"] = vitality;
        }
    }
    for (const QString &field : {"deathSuccess", "deathFail"}) {
        if (!changed(field)) continue;
        auto death = data.value("deathSaves").toObject();
        const auto flags = variantBoolArray(changes.value(field), 3);
        death[field == "deathSuccess" ? "success" : "fail"] = flags;
        data["deathSaves"] = death;
        int marked = 0;
        for (int i = 0; i < 3; ++i) {
            const bool checked = flags.at(i).toBool();
            marked += checked;
            writeField(vitality, field + "_" + QString::number(i), checked);
        }
        vitality[field == "deathSuccess" ? "deathSuccesses" : "deathFails"] = marked;
        data["vitality"] = vitality;
    }
    auto text = data.value("text").toObject();
    for (const QString &key : {"personality","ideals","bonds","flaws","features","equipment"}) {
        if (!changed(key)) continue;
        const QString field = key == "features" ? QString("traits") : key;
        text[field] = editText(text.value(field), changes.value(key).toString());
        data["text"] = text;
    }
    if (changed("weapons"))
        data["weaponsList"] = mergeWeapons(data.value("weaponsList").toArray(), changes.value("weapons").toList());

    if (changed("spellAbility")) {
        const auto ability = changes.value("spellAbility");
        writeField(data, "spellAbility", ability);
        auto info = data.value("spellsInfo").toObject();
        auto base = info.value("base").toObject();
        base["code"] = ability.toString();
        info["base"] = base;
        data["spellsInfo"] = info;
    }
    if (changed("spellTexts")) {
        const auto lines = changes.value("spellTexts").toList();
        for (int level = 0; level < lines.size() && level <= 9; ++level) {
            const QString key = QString("spells-level-%1").arg(level);
            if (lines.at(level).toString() != tipTapToPlain(text.value(key)))
                text[key] = editText(text.value(key), lines.at(level).toString());
        }
        data["text"] = text;
    }
    if (changed("spellSlots") || changed("expendedSlots")) {
        auto spells = data.value("spells").toObject();
        const auto counts = changes.value("spellSlots").toList();
        const auto oldCounts = before.value("spellSlots").toList();
        for (int i = 1; i < counts.size() && i <= 9; ++i)
            if (counts.at(i).toInt() != oldCounts.at(i).toInt())
                writeField(spells, QString("slots-%1").arg(i), counts.at(i).toInt());

        const auto spent = changes.value("expendedSlots").toList();
        const auto previous = before.value("expendedSlots").toList();
        auto levels = spells.value("expendedSlots").toArray();
        for (int i = 1; i < spent.size() && i <= 9; ++i) {
            const auto flags = variantBoolArray(spent.at(i));
            const auto old = variantBoolArray(previous.at(i));
            if (flags == old) continue;
            while (levels.size() <= i) levels.append(QJsonArray{});
            levels.replace(i,flags);
            for (int j = 0; j < qMax(old.size(),flags.size()); ++j) {
                const bool checked = j < flags.size() && flags.at(j).toBool();
                if ((j < old.size() && old.at(j).toBool()) == checked) continue;
                const auto key = slotKey(i,j);
                auto flag = spells.value(key).toObject();
                flag["isChecked"] = checked;
                spells[key] = flag;
            }
        }
        if (!levels.isEmpty()) spells["expendedSlots"] = levels;
        data["spells"] = spells;
    }
    if (changed("classic")) patchClassic(data, changes.value("classic").toMap());
    return data;
}
