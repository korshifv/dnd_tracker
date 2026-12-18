#include "CampaignStore.h"
#include "Storage.h"

#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLockFile>
#include <QSaveFile>
#include <QUuid>

namespace {
bool valid(const QByteArray &bytes) {
    const auto doc = QJsonDocument::fromJson(bytes).object();
    return doc.value("version").toInt() == 1 && doc.value("records").isArray()
        && doc.value("inventory").isArray() && doc.value("refs").isArray();
}

bool replaceFile(const QString &path, const QByteArray &bytes) {
    QSaveFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size() && file.commit();
}
}

CampaignStore::CampaignStore(QObject *parent)
    : QObject(parent), path(Storage::appDataDir() + "/campaign.json") {}

QString CampaignStore::newId() const {
    return QUuid::createUuid().toString(QUuid::WithoutBraces);
}

QString CampaignStore::read() {
    writable = false;
    previous.clear();
    QFile f(path);
    existed = f.exists();
    if (!existed) {
        writable = true;
        return QStringLiteral(R"({"version":1,"refs":[],"records":[],"inventory":[]})");
    }
    if (f.open(QIODevice::ReadOnly)) {
        previous = f.readAll();
        if (f.error() == QFileDevice::NoError && valid(previous)) {
            writable = true;
            return QString::fromUtf8(previous);
        }
    }
    emit operationFailed(tr("Не удалось открыть campaign.json. Запись отключена. Проверьте копию .bak."));
    return {};
}

bool CampaignStore::write(const QString &json) {
    const auto bytes = json.toUtf8();
    if (!writable || !valid(bytes)) {
        emit operationFailed(tr("Хранилище кампании недоступно для записи"));
        return false;
    }
    QLockFile lock(path + ".lock");
    if (!lock.tryLock(100)) {
        emit operationFailed(tr("Данные кампании заняты другим процессом"));
        return false;
    }
    QFile file(path);
    if (file.exists() != existed || (existed &&
        (!file.open(QIODevice::ReadOnly) || file.readAll() != previous || file.error() != QFileDevice::NoError))) {
        emit operationFailed(tr("Кампания изменилась на диске. Откройте приложение заново."));
        return false;
    }
    file.close();
    if (bytes == previous) return true;
    if ((existed && !replaceFile(path + ".bak", previous)) || !replaceFile(path, bytes)) {
        emit operationFailed(tr("Ошибка записи кампании. Данные не изменены."));
        return false;
    }
    existed = true;
    previous = bytes;
    return true;
}
