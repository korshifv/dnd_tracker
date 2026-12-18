#include "AppController.h"
#include "CharacterDocument.h"
#include "CharacterRepositoryModel.h"
#include "InitiativeModel.h"
#include "JsonUtils.h"
#include "NotesModel.h"
#include "Storage.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonParseError>

#include "SheetCodec.h"
#include <QSaveFile>

AppController::AppController(CharacterRepositoryModel *characters,
                             InitiativeModel *initiative,
                             NotesModel *notes,
                             QObject *parent)
    : QObject(parent), m_characters(characters), m_initiative(initiative), m_notes(notes) {
    connect(this, &AppController::characterSaved, m_initiative, &InitiativeModel::refreshCharacter);
    connect(m_initiative, &InitiativeModel::characterUpdated, m_characters, &CharacterRepositoryModel::refresh);
    connect(m_characters, &CharacterRepositoryModel::operationFailed,
            this, [this](const QString &m) { setError(m); });
    connect(m_initiative, &InitiativeModel::operationFailed,
            this, [this](const QString &m) { setError(m); });
    connect(m_notes, &NotesModel::operationFailed,
            this, [this](const QString &m) { setError(m); });
}

bool AppController::importCharacter(const QUrl &url) {
    clearError();
    const QString sourcePath = url.isLocalFile()
        ? url.toLocalFile()
        : url.toString(QUrl::FullyEncoded);
    QFile source(sourcePath);
    if (sourcePath.isEmpty() || !source.open(QIODevice::ReadOnly)) {
        setError(tr("Не удалось открыть выбранный файл"));
        return false;
    }
    const QByteArray bytes = source.readAll();
    CharacterDocument parsed;
    if (!parsed.loadBytes(bytes, sourcePath)) {
        setError(tr("Некорректный JSON или повреждённые данные LSS"));
        return false;
    }

    QString fileName = url.fileName();
    if (fileName.isEmpty())
        fileName = QFileInfo(sourcePath).fileName();
    if (fileName.isEmpty())
        fileName = "character.json";
    if (!fileName.endsWith(".json", Qt::CaseInsensitive))
        fileName += ".json";
    const QString destination = uniqueDestinationPath(fileName);
    QSaveFile target(destination);
    if (!target.open(QIODevice::WriteOnly) || target.write(bytes) != bytes.size()
        || !target.commit()) {
        setError(tr("Не удалось импортировать персонажа"));
        return false;
    }
    m_characters->refresh();
    return true;
}

QVariantMap AppController::characterDetails(const QString &path) const {
    CharacterDocument document;
    if (!document.load(path))
        return {};

    return SheetCodec::fields(document);
}

bool AppController::saveCharacterBasics(const QString &path, const QVariantMap &v) {
    clearError();
    CharacterDocument document;
    if (!document.load(path)) {
        setError(tr("Не удалось открыть персонажа"));
        return false;
    }

    const auto data = SheetCodec::merge(document, v);
    if (data == document.getData()) return true;
    document.updateFullData(data);
    if (!document.save()) {
        setError(tr("Не удалось сохранить персонажа"));
        return false;
    }

    m_characters->refresh();
    emit characterSaved(path);
    return true;
}

QString AppController::characterPathByName(const QString &name) const {
    QDir dir(Storage::charactersDir());
    for (const QString &file : dir.entryList({"*.json"}, QDir::Files, QDir::Name)) {
        const QString path = dir.absoluteFilePath(file);
        CharacterDocument doc;
        if (doc.load(path) && doc.getName().compare(name, Qt::CaseInsensitive) == 0)
            return path;
    }
    return {};
}

void AppController::clearError() {
    if (m_lastError.isEmpty()) return;
    m_lastError.clear();
    emit lastErrorChanged();
}

void AppController::setError(const QString &message) {
    if (m_lastError == message) return;
    m_lastError = message;
    emit lastErrorChanged();
}

QString AppController::uniqueDestinationPath(const QString &fileName) const {
    QDir dir(Storage::charactersDir());
    QFileInfo info(fileName);
    QString base = info.completeBaseName();
    base.replace(' ', '_');
    if (base.isEmpty()) base = "character";
    const QString ext = info.suffix().isEmpty() ? "json" : info.suffix();
    QString path = dir.filePath(base + "." + ext);
    for (int i = 1; QFileInfo::exists(path); ++i)
        path = dir.filePath(QString("%1_%2.%3").arg(base).arg(i).arg(ext));
    return path;
}
