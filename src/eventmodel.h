#pragma once
#include <QAbstractListModel>
#include <QDateTime>
#include <QSet>

struct EventEntry {
    QString stamp, kind, title, detail;
    QByteArray bytes;
    bool valid = true;
    QString decodedText{}, session{}, origin{}, request{};
    QDateTime time{};
    qsizetype originalSize=0;
    bool truncated=false;
    int payloadOffset=0, payloadLength=-1;
    QString sender{};
    bool fromTarget=false, datagram=false;
};

class EventModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    Q_PROPERTY(qulonglong dropped READ dropped NOTIFY countChanged)
    Q_PROPERTY(int selectedCount READ selectedCount NOTIFY selectionChanged)
    Q_PROPERTY(QString latestId READ latestId NOTIFY countChanged)
public:
    explicit EventModel(int capacity, QObject *parent = nullptr);
    enum Role { StampRole = Qt::UserRole+1, KindRole, TitleRole, DetailRole, HexRole, TextRole, ValidRole, EventIdRole, EventSelectedRole, SenderRole, FromTargetRole, DatagramRole };
    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    void append(QList<EventEntry> entries);
    void clear();
    const QList<EventEntry> &entries() const { return m_entries; }
    qulonglong dropped() const { return m_dropped; }
    QString latestId() const {return QString::number(m_nextId);}
    qulonglong sequence() const {return m_nextId;}
    qulonglong firstRetained() const {return m_ids.isEmpty()?m_nextId+1:m_ids.first().toULongLong();}
    QString idAt(int row) const {return m_ids.at(row);}
    int selectedCount() const { return int(m_selected.size()); }
    Q_INVOKABLE bool setEventSelected(const QString &id, bool selected);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE QString selectedText(bool hex, bool detailed, bool protocol) const;
    Q_INVOKABLE QString continuousText(bool hex) const;
    Q_INVOKABLE QVariantList continuousEntries(bool hex) const;
    Q_INVOKABLE QVariantMap packet(const QString &id) const;
    Q_INVOKABLE QVariantMap selectedPacket() const;
signals:
    void countChanged();
    void selectionChanged();
private:
    int m_capacity;
    qulonglong m_dropped = 0;
    QList<EventEntry> m_entries;
    QList<QString> m_ids;
    QSet<QString> m_selected;
    qulonglong m_nextId = 0;
};
