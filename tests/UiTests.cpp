#include "AppController.h"
#include "CampaignStore.h"
#include "CharacterRepositoryModel.h"
#include "InitiativeModel.h"
#include "NotesModel.h"
#include "Storage.h"

#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QSettings>
#include <utility>
#include <QtTest>

class UiTests : public QObject {
    Q_OBJECT
private slots:
    void campaign() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        QVERIFY(qputenv("DND_TRACKER_DATA_DIR",tmp.path().toLocal8Bit()));
        QCOMPARE(QDir(Storage::appDataDir()),QDir(tmp.path()));
        QCoreApplication::setOrganizationName("TrackerTest");
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,tmp.path());
        QVERIFY(Storage::ensureDirs());
        QQuickStyle::setStyle("Basic");

        QFile hero(Storage::charactersDir()+"/test.json");
        QVERIFY(hero.open(QFile::WriteOnly));
        hero.write(R"({"name":"Test","vitality":{"hp-current":{"value":15}}})");
        hero.close();
        CharacterRepositoryModel characters;
        NotesModel notes;
        QVERIFY(notes.createNote("","Entry"));
        QVERIFY(notes.saveText("Entry.md","[[Test]]"));
        InitiativeModel combat;
        AppController controller(&characters,&combat,&notes);
        CampaignStore vault;
        QStringList errors;
        QQmlApplicationEngine engine;
        const auto dir = QDir::current();
        engine.addImportPath(dir.absolutePath());
        auto *ctx = engine.rootContext();
        ctx->setContextProperty("Characters",&characters);
        ctx->setContextProperty("App",&controller);
        ctx->setContextProperty("Initiative",&combat);
        ctx->setContextProperty("Notes",&notes);
        ctx->setContextProperty("Vault",&vault);
        connect(&engine,&QQmlEngine::warnings,this,[&errors](const QList<QQmlError> &warnings){
            for (const auto &w : warnings) errors.append(w.toString());
        });
        engine.load(QUrl::fromLocalFile(dir.absoluteFilePath("Smoke.qml")));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = engine.rootObjects().first();
        QTest::qWait(100);
        QVariant result;
        QVERIFY(QMetaObject::invokeMethod(window,"exercise",Q_RETURN_ARG(QVariant,result)));
        QCOMPARE(result.toString(),QString("ok"));
        QTest::qWait(100);
        for (const auto &line : std::as_const(errors)) {
            QVERIFY2(!line.contains("Binding loop") && !line.contains("ReferenceError") &&
                !line.contains("TypeError") && !line.contains("Unable to assign"), qPrintable(line));
        }
        QCOMPARE(combat.rowCount(),3);
        combat.applyDamage(0,2);
        QCOMPARE(combat.data(combat.index(0),InitiativeModel::HpRole).toInt(),9);
        QCOMPARE(combat.data(combat.index(1),InitiativeModel::HpRole).toInt(),11);
        combat.flush();
        InitiativeModel reopened;
        QCOMPARE(reopened.data(reopened.index(0),InitiativeModel::ReferenceRole).toString(),QString("demo-owl"));
        CampaignStore other;
        const auto saved = other.read();
        QVERIFY(saved.contains("test-item"));
        QVERIFY(QFileInfo::exists(Storage::appDataDir()+"/campaign.json.bak"));
        QVERIFY(!vault.write("{}"));
        QVERIFY(vault.write(saved+" "));
        QVERIFY(!other.write(saved));
        QFile bad(Storage::appDataDir()+"/campaign.json");
        QVERIFY(bad.open(QIODevice::WriteOnly));
        bad.write("{bad");
        bad.close();
        QVERIFY(other.read().isEmpty());
        QVERIFY(!other.write(saved));
        QVERIFY(bad.open(QIODevice::ReadOnly));
        QCOMPARE(bad.readAll(),QByteArray("{bad"));
    }
};
QTEST_MAIN(UiTests)
#include "UiTests.moc"
