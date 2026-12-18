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

QString CampaignStore::readCollection(const QUrl &url) {
    QFile f(url.isLocalFile() ? url.toLocalFile() : url.toString(QUrl::FullyEncoded));
    if (f.open(QIODevice::ReadOnly)) {
        const int limit = 8 * 1024 * 1024;
        const auto bytes = f.read(limit+1);
        if (f.error() == QFileDevice::NoError && !bytes.isEmpty() && bytes.size() <= limit)
            return QString::fromUtf8(bytes);
    }
    emit operationFailed(tr("Нужен непустой JSON до 8 МБ"));
    return {};
}

bool CampaignStore::exportCollection(const QUrl &url, const QString &json) {
    const auto bytes = json.toUtf8();
    if (url.isLocalFile()) {
        const auto fileName = url.toLocalFile();
        const auto relative = QDir(Storage::appDataDir()).relativeFilePath(fileName);
        if (!relative.startsWith("../") && !QDir::isAbsolutePath(relative)) {
            emit operationFailed(tr("Выберите папку вне рабочих данных трекера"));
            return false;
        }
        if (replaceFile(fileName,bytes)) return true;
    } else if (url.scheme() == "content") {
        // Android's document picker provides a single writable URI, without rename access.
        QFile target(url.toString(QUrl::FullyEncoded));
        if (target.open(QIODevice::WriteOnly | QIODevice::Truncate) &&
            target.write(bytes) == bytes.size() && target.flush()) return true;
    }
    emit operationFailed(tr("Не удалось экспортировать сборник"));
    return false;
}
