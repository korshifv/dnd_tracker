#include "CharacterDocument.h"
#include "JsonUtils.h"

#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>
#include <QtTest>
#include <QJsonArray>
#include "SheetCodec.h"
#include "InitiativeModel.h"
#include "Storage.h"

class CoreTests : public QObject {
    Q_OBJECT

private slots:
    void parsesNumericStrings();
    void initiativeUsesDexterityModifier();
    void lssRoundTripPreservesUnknownData();
    void rejectsBrokenNestedLssData();
    void sheetRoundTrip();
    void linkedCombat();
};

void CoreTests::parsesNumericStrings() {
    const QJsonObject data{
        {"vitality", QJsonObject{
            {"initiative", QJsonObject{{"value", "+3"}}},
            {"negative", QJsonObject{{"value", " -2 "}}},
            {"bad", QJsonObject{{"value", "nope"}}}
        }}
    };

    QCOMPARE(JsonUtils::safeGetInt(data, {"vitality", "initiative"}), 3);
    QCOMPARE(JsonUtils::safeGetInt(data, {"vitality", "negative"}), -2);
    QCOMPARE(JsonUtils::safeGetInt(data, {"vitality", "bad"}, 17), 17);
}

void CoreTests::initiativeUsesDexterityModifier() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString path = directory.filePath("initiative.json");

    const QJsonObject character{
        {"stats", QJsonObject{
            {"dex", QJsonObject{{"score", 20}}}
        }},
        {"vitality", QJsonObject{
            // Deliberately stale: the character's real initiative is DEX +5.
            {"initiative", QJsonObject{{"value", 0}}}
        }}
    };

    QFile file(path);
    QVERIFY(file.open(QIODevice::WriteOnly));
    file.write(QJsonDocument(character).toJson());
    file.close();

    CharacterDocument document;
    QVERIFY(document.load(path));
    QCOMPARE(document.getInitiative(), 5);
}

void CoreTests::lssRoundTripPreservesUnknownData() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString path = directory.filePath("character.json");

    const QJsonObject inner{
        {"name", QJsonObject{{"value", "Тестовый герой"}}},
        {"stats", QJsonObject{
            {"dex", QJsonObject{{"score", 16}}}
        }},
        {"vitality", QJsonObject{
            {"hp-current", QJsonObject{{"value", 10}}},
            {"hp-max", QJsonObject{{"value", 15}}},
            {"initiative", QJsonObject{{"value", "+3"}}}
        }},
        {"unknownSection", QJsonObject{{"keepMe", 42}}}
    };
    const QJsonObject root{
        {"data", QString::fromUtf8(QJsonDocument(inner).toJson(QJsonDocument::Compact))},
        {"metadata", QJsonObject{{"source", "test"}}}
    };

    QFile initial(path);
    QVERIFY(initial.open(QIODevice::WriteOnly));
    initial.write(QJsonDocument(root).toJson());
    initial.close();

    CharacterDocument document;
    QVERIFY(document.load(path));
    QCOMPARE(document.getName(), QStringLiteral("Тестовый герой"));
    QCOMPARE(document.getInitiative(), 3);
    QCOMPARE(document.getHp(), 10);

    document.setHp(7);
    QVERIFY(document.save());

    QFile saved(path);
    QVERIFY(saved.open(QIODevice::ReadOnly));
    const QJsonDocument savedRootDocument = QJsonDocument::fromJson(saved.readAll());
    QVERIFY(savedRootDocument.isObject());
    const QJsonObject savedRoot = savedRootDocument.object();
    QCOMPARE(savedRoot.value("metadata").toObject().value("source").toString(),
             QStringLiteral("test"));

    const QJsonDocument savedInnerDocument =
        QJsonDocument::fromJson(savedRoot.value("data").toString().toUtf8());
    QVERIFY(savedInnerDocument.isObject());
    const QJsonObject savedInner = savedInnerDocument.object();
    QCOMPARE(savedInner.value("unknownSection").toObject().value("keepMe").toInt(), 42);
    QCOMPARE(JsonUtils::safeGetInt(savedInner, {"vitality", "hp-current"}), 7);
    QCOMPARE(savedInner.value("vitality").toObject()
                 .value("initiative").toObject().value("value").toString(),
             QStringLiteral("+3"));
}

void CoreTests::rejectsBrokenNestedLssData() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString path = directory.filePath("broken.json");

    QFile file(path);
    QVERIFY(file.open(QIODevice::WriteOnly));
    file.write(QJsonDocument(QJsonObject{
        {"data", QStringLiteral("{this is not json")},
        {"metadata", QJsonObject{{"important", true}}}
    }).toJson());
    file.close();

    CharacterDocument document;
    QVERIFY(!document.load(path));
}

void CoreTests::sheetRoundTrip() {
    // Deliberately synthetic: never check in users' LSS exports.
    const auto original = QJsonDocument::fromJson(R"json({
        "skills":{"perception":{"baseStat":"wis","isProf":2,"customPassive":22}},
        "vitality":{"hp-current":{"value":15,"meta":true},"hp-max":{"value":19}},
        "coins":{"pp":{"value":42},"gp":{"value":17}},
        "subInfo":{"age":{"value":120,"label":"years"}},
        "text":{"notes-1":{"value":"Keep me"},"traits":{"value":"Original"},
                "spells-level-1":{"value":{"data":{"type":"doc","content":[
                   {"type":"paragraph","content":[{"type":"text","text":"First","marks":[{"type":"link","attrs":{"href":"test"}}]}]},
                   {"type":"paragraph","content":[{"type":"spell","attrs":{"spellName":"Second"}}]}
                ]}}}},
        "weaponsList":[{"id":"a","name":{"value":"A"}},{"id":"b","name":{"value":"B","other":7},"dmgType":{"value":"ice"}}],
        "bonuses":[{"target":"weapon.b.attack","expr":"3"}],
        "spells":{"slots-1":{"value":2},"level-1-slot-0":{"isChecked":true,"other":2},
                  "slots-2":{"value":1},"expendedSlots":[[],[false,false],[true]]}
    })json").object();
    const auto nested = QString::fromUtf8(QJsonDocument(original).toJson());
    const QJsonObject root{{"data",nested},{"metadata",11}};
    QTemporaryDir directory;
    const auto path = directory.filePath("hero.json");
    CharacterDocument doc;
    QVERIFY(doc.loadBytes(QJsonDocument(root).toJson(),path));
    const auto values = SheetCodec::fields(doc);
    QCOMPARE(values.value("passivePerceptionOverride").toInt(),22);
    const auto classic = values.value("classic").toMap();
    QCOMPARE(classic.value("age").toString(),QString("120"));
    QCOMPARE(classic.value("pp").toInt(),42);
    QCOMPARE(values.value("sections").toList().size(),1);
    const auto texts = values.value("spellTexts").toList();
    QCOMPARE(texts.at(1).toString(),QString("First\nSecond"));
    const auto spent = values.value("expendedSlots").toList();
    QCOMPARE(spent.size(),10);
    const QVariantList firstLevel{QVariant(true), QVariant(false)};
    const QVariantList secondLevel{QVariant(true)};
    QCOMPARE(spent.at(1).toList(),firstLevel);
    QCOMPARE(spent.at(2).toList(),secondLevel);
    QCOMPARE(SheetCodec::merge(doc,values),original);

    auto hpOnly = values;
    hpOnly["hp"] = 14;
    doc.updateFullData(SheetCodec::merge(doc,hpOnly));
    QVERIFY(doc.save());
    QVERIFY(doc.load(path));
    QCOMPARE(doc.getHp(),14);
    QCOMPARE(doc.getRoot().value("metadata").toInt(),11);
    auto expected = original;
    expected["vitality"] = QJsonObject{
        {"hp-current",QJsonObject{{"value",14},{"meta",true}}},
        {"hp-max",QJsonObject{{"value",19}}}};
    QCOMPARE(doc.getData(),expected);

    auto edited = values.value("weapons").toList().last().toMap();
    edited["name"] = "Edited";
    auto newSpells = texts;
    newSpells[1] = "First\nThird";
    auto used = spent;
    used[1] = QVariantList{false,true};
    const auto patched = SheetCodec::merge(doc,{
        {"weapons",QVariantList{edited}}, {"spellTexts",newSpells},
        {"expendedSlots",used}, {"classic",QVariantMap{{"pp",37},{"age","121"}}},
        {"passivePerceptionOverride",-1}});
    const auto weapon = patched.value("weaponsList").toArray().at(0).toObject();
    QCOMPARE(weapon.value("id").toString(),QString("b"));
    QCOMPARE(JsonUtils::safeGetInt(weapon,{"name","other"}),7);
    QCOMPARE(JsonUtils::safeGetString(weapon,{"dmgType"}),QString("ice"));
    QCOMPARE(patched.value("bonuses"),original.value("bonuses"));
    QCOMPARE(JsonUtils::safeGetInt(patched,{"coins","pp"}),37);
    QCOMPARE(JsonUtils::safeGetString(patched,{"subInfo","age","label"}),QString("years"));
    const QStringList key{"text","spells-level-1","value","data","content"};
    QCOMPARE(JsonUtils::safeGetValue(patched,key).toArray().at(0),
             JsonUtils::safeGetValue(original,key).toArray().at(0));
    doc.updateFullData(patched);
    const auto result = SheetCodec::fields(doc);
    QCOMPARE(result.value("passivePerceptionOverride").toInt(),-1);
    QCOMPARE(result.value("expendedSlots").toList(),used);
    QCOMPARE(result.value("spellTexts").toList(),newSpells);
}

void CoreTests::linkedCombat() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    QVERIFY(qputenv("DND_TRACKER_DATA_DIR",directory.path().toLocal8Bit()));
    QCOMPARE(QDir(Storage::appDataDir()),QDir(directory.path()));
    QVERIFY(Storage::ensureDirs());
    const auto path = directory.filePath("characters/a.json");
    CharacterDocument doc;
    doc.setFilePath(path);
    doc.setHpMax(20);
    doc.setHp(11);
    doc.setHpTemp(5);
    QVERIFY(doc.save());

    const QByteArray corrupt("{broken");
    QFile state(Storage::stateFilePath());
    QVERIFY(state.open(QIODevice::WriteOnly));
    state.write(corrupt);
    state.close();
    InitiativeModel model;
    model.flush();
    QVERIFY(state.open(QIODevice::ReadOnly));
    QCOMPARE(state.readAll(),corrupt);
    state.close();
    QVERIFY(model.addCharacter(path));
    doc.setHp(18);
    QVERIFY(doc.save());
    model.refreshCharacter(path);
    const auto hp = [&]() {return model.data(model.index(0,0),InitiativeModel::HpRole).toInt();};
    QCOMPARE(hp(),18);
    model.applyDamage(0,7);
    QCOMPARE(hp(),16);
    QVERIFY(doc.load(path));
    QCOMPARE(doc.getHpTemp(),0);
    QCOMPARE(doc.getHp(),16);
    model.applyHeal(0,10);
    QCOMPARE(hp(),20);
    model.applyDamage(0,30);
    QCOMPARE(hp(),0);
    model.addBlank();
    model.addBlank();
    model.setName(0,"A");
    model.setName(1,"B");
    model.setName(2,"C");
    model.setInitiative(0,21);
    model.setInitiative(1,14);
    model.setInitiative(2,7);
    model.nextTurn();
    model.nextTurn();
    model.removeAt(1);
    QCOMPARE(model.currentTurnName(),QString("C"));
    model.flush();
    const auto backups = QDir(directory.path()).entryList({"*.bak"},QDir::Files | QDir::Hidden);
    QCOMPARE(backups.size(),1);
    QFile backup(directory.filePath(backups.first()));
    QVERIFY(backup.open(QIODevice::ReadOnly));
    QCOMPARE(backup.readAll(),corrupt);
}

QTEST_MAIN(CoreTests)
#include "CoreTests.moc"
