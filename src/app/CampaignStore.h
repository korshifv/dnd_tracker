#pragma once

#include <QObject>
#include <QByteArray>
#include <QString>
#include <QUrl>

// The index, custom records and all bags share a single transaction.
// Markdown, character JSON and encounter files stay independently readable.
class CampaignStore : public QObject {
    Q_OBJECT
public:
    explicit CampaignStore(QObject *parent = nullptr);
    Q_INVOKABLE QString read();
    Q_INVOKABLE bool write(const QString &json);
    Q_INVOKABLE QString newId() const;
    Q_INVOKABLE QString readCollection(const QUrl &url);
    Q_INVOKABLE bool exportCollection(const QUrl &url, const QString &json);
signals:
    void operationFailed(const QString &message);
private:
    QString path;
    QByteArray previous;
    bool writable = false;
    bool existed = false;
};
