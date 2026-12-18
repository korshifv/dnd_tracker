#pragma once

#include <QJsonObject>
#include <QVariantMap>
class CharacterDocument;

namespace SheetCodec {
QVariantMap fields(const CharacterDocument &document);
QJsonObject merge(const CharacterDocument &document, const QVariantMap &changes);
}
