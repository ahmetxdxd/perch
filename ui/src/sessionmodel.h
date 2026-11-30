#pragma once
#include <QAbstractListModel>
#include <QJsonArray>
#include <QJsonObject>
#include <QVariantMap>

// The daemon's sessions. Rows are updated in place, so that open cards, running
// animations and half-typed texts survive every snapshot.
class SessionModel : public QAbstractListModel {
    Q_OBJECT
public:
    using QAbstractListModel::QAbstractListModel;

    static const QList<QByteArray> &fields()
    {
        static const QList<QByteArray> names{"agent", "session", "state", "detail", "project", "pid",
                                             "since", "started", "tools", "subagents", "prompt", "reply",
                                             "log", "inbox", "asks"};
        return names;
    }

    int rowCount(const QModelIndex &parent = {}) const override
    {
        return parent.isValid() ? 0 : int(m_rows.size());
    }
    QVariant data(const QModelIndex &index, int role) const override
    {
        const int f = role - Qt::UserRole;
        if (!index.isValid() || index.row() >= m_rows.size() || f < 0 || f >= fields().size())
            return {};
        return m_rows[index.row()].value(QLatin1String(fields()[f]));
    }
    QHash<int, QByteArray> roleNames() const override
    {
        QHash<int, QByteArray> names;
        for (int i = 0; i < fields().size(); ++i)
            // "state" is already taken by QQuickItem.
            names[Qt::UserRole + i] = fields()[i] == "state" ? QByteArray("agentState") : fields()[i];
        return names;
    }

    const QList<QVariantMap> &rows() const { return m_rows; }
    static QString keyOf(const QVariantMap &row)
    {
        return row["agent"].toString() + QLatin1Char('/') + row["session"].toString();
    }

    void update(const QJsonArray &sessions)
    {
        QList<QVariantMap> next;
        for (const auto &s : sessions)
            next << complete(s.toObject().toVariantMap());

        for (int i = int(m_rows.size()) - 1; i >= 0; --i) {
            if (indexOf(next, keyOf(m_rows[i])) < 0) {
                beginRemoveRows({}, i, i);
                m_rows.removeAt(i);
                endRemoveRows();
            }
        }
        for (int i = 0; i < next.size(); ++i) {
            const int at = indexOf(m_rows, keyOf(next[i]));
            if (at < 0) {
                beginInsertRows({}, i, i);
                m_rows.insert(i, next[i]);
                endInsertRows();
                continue;
            }
            if (at != i) {
                beginMoveRows({}, at, at, {}, at < i ? i + 1 : i);
                m_rows.move(at, i);
                endMoveRows();
            }
            QList<int> roles;
            for (int f = 0; f < fields().size(); ++f) {
                const QString name = QLatin1String(fields()[f]);
                if (m_rows[i].value(name) != next[i].value(name))
                    roles << Qt::UserRole + f;
            }
            if (!roles.isEmpty()) {
                m_rows[i] = next[i];
                emit dataChanged(index(i), index(i), roles);
            }
        }
    }

private:
    static QVariantMap complete(QVariantMap row)
    {
        for (const char *name : {"log", "inbox", "asks"})
            if (!row.contains(QLatin1String(name)))
                row[QLatin1String(name)] = QVariantList();
        for (const char *name : {"detail", "project", "prompt", "reply"})
            if (!row.contains(QLatin1String(name)))
                row[QLatin1String(name)] = QString();
        for (const char *name : {"pid", "since", "started", "tools", "subagents"})
            row[QLatin1String(name)] = row.value(QLatin1String(name)).toDouble();
        return row;
    }
    static int indexOf(const QList<QVariantMap> &rows, const QString &key)
    {
        for (int i = 0; i < rows.size(); ++i)
            if (keyOf(rows[i]) == key)
                return i;
        return -1;
    }

    QList<QVariantMap> m_rows;
};
