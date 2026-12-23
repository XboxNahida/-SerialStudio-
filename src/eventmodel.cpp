#include "eventmodel.h"

static QString sourceLabel(const EventEntry &entry)
{
    if(entry.sender.isEmpty())return {};
    return QStringLiteral("来源：")+entry.sender+(entry.datagram ?
        (entry.fromTarget?QStringLiteral(" · 发送目标"):QStringLiteral(" · 其他来源")):QString());
}

EventModel::EventModel(int capacity, QObject *parent) : QAbstractListModel(parent), m_capacity(qMax(1, capacity)) {}
int EventModel::rowCount(const QModelIndex &parent) const { return parent.isValid() ? 0 : int(m_entries.size()); }
QVariantMap EventModel::packet(const QString &id) const
{
    const auto index=m_ids.indexOf(id);
    if(index<0)return {};
    const auto &entry=m_entries.at(index);
    if(entry.bytes.isEmpty())return {};
    const auto payload=entry.bytes.mid(entry.payloadOffset,entry.payloadLength);
    return {{"id",id},{"heading",entry.title},{"hex",QString::fromLatin1(entry.bytes.toHex(' ')).toUpper()},
            {"bytes",payload},{"offset",entry.payloadOffset},{"length",payload.size()},{"truncated",entry.truncated},
            {"valid",entry.valid},{"demo",entry.kind=="DEMO"},{"source",sourceLabel(entry)}};
}
QVariantMap EventModel::selectedPacket() const
{
    if(m_selected.size()!=1)return {};
    return packet(*m_selected.cbegin());
}
QVariant EventModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= m_entries.size()) return {};
    const auto &e = m_entries[index.row()];
    switch (role) {
    case StampRole: return e.stamp;
    case KindRole: return e.kind;
    case TitleRole: return e.title;
    case DetailRole: return e.detail;
    case HexRole: return QString::fromLatin1(e.bytes.toHex(' ')).toUpper();
    case TextRole: {
        auto text=e.decodedText.isNull() ? QString::fromUtf8(e.bytes) : e.decodedText;
        return text.replace(QChar::Null,QChar(0x2400));
    }
    case ValidRole: return e.valid;
    case EventIdRole: return m_ids[index.row()];
    case EventSelectedRole: return m_selected.contains(m_ids[index.row()]);
    case SenderRole: return e.sender;
    case FromTargetRole: return e.fromTarget;
    case DatagramRole: return e.datagram;
    default: return {};
    }
}
QHash<int, QByteArray> EventModel::roleNames() const
{ return {{StampRole,"stamp"},{KindRole,"kind"},{TitleRole,"heading"},{DetailRole,"detail"},{HexRole,"hexData"},{TextRole,"textData"},{ValidRole,"valid"},{EventIdRole,"eventId"},{EventSelectedRole,"eventSelected"},
          {SenderRole,"senderEndpoint"},{FromTargetRole,"fromConfiguredTarget"},{DatagramRole,"networkDatagram"}}; }
void EventModel::append(QList<EventEntry> entries)
{
    if (entries.isEmpty()) return;
    if (entries.size() > m_capacity) {
        const auto overflow = entries.size()-m_capacity;
        m_dropped += qulonglong(overflow); entries.remove(0, overflow);
    }
    const int removeCount = qMax(0, int(m_entries.size()+entries.size())-m_capacity);
    bool selectionRemoved = false;
    if (removeCount) {
        beginRemoveRows({}, 0, removeCount-1);
        for (int i = 0; i < removeCount; ++i) selectionRemoved |= m_selected.remove(m_ids[i]);
        m_ids.remove(0, removeCount);
        m_entries.remove(0, removeCount); m_dropped += qulonglong(removeCount);
        endRemoveRows();
    }
    beginInsertRows({}, int(m_entries.size()), int(m_entries.size()+entries.size()-1));
    for (qsizetype i = 0; i < entries.size(); ++i) m_ids.append(QString::number(++m_nextId));
    m_entries += entries;
    endInsertRows(); emit countChanged();
    if (selectionRemoved) emit selectionChanged();
}
void EventModel::clear()
{
    beginResetModel(); m_entries.clear(); m_ids.clear(); m_selected.clear(); m_dropped = 0; endResetModel();
    emit countChanged(); emit selectionChanged();
}
bool EventModel::setEventSelected(const QString &id, bool selected)
{
    const auto row = m_ids.indexOf(id);
    if (row < 0) return false;
    if (m_selected.contains(id) == selected) return true;
    if (selected) m_selected.insert(id); else m_selected.remove(id);
    emit dataChanged(index(int(row)), index(int(row)), {EventSelectedRole});
    emit selectionChanged();
    return true;
}
void EventModel::selectAll()
{
    if (m_selected.size() == m_ids.size()) return;
    m_selected = QSet<QString>(m_ids.begin(), m_ids.end());
    emit dataChanged(index(0), index(rowCount()-1), {EventSelectedRole});
    emit selectionChanged();
}
void EventModel::clearSelection()
{
    if (m_selected.isEmpty()) return;
    m_selected.clear();
    if (!m_entries.isEmpty()) emit dataChanged(index(0), index(rowCount()-1), {EventSelectedRole});
    emit selectionChanged();
}
QString EventModel::selectedText(bool hex, bool detailed, bool protocol) const
{
    QStringList lines;
    for (int row = 0; row < rowCount(); ++row) {
        if (!m_selected.contains(m_ids[row])) continue;
        const auto &entry = m_entries[row];
        if (protocol) {
            QString title = entry.title;
            if (entry.kind == "DEMO") title += QStringLiteral(" · 离线演示");
            lines.append(detailed ? entry.stamp + " " + title : title);
            if(!entry.sender.isEmpty())lines.append(sourceLabel(entry));
            if (!entry.detail.isEmpty()) lines.append(entry.detail);
            if (detailed && !entry.bytes.isEmpty()) lines.append(data(index(row), HexRole).toString());
        } else {
            lines.append(detailed ? entry.stamp + " " + entry.kind : entry.kind);
            if(!entry.sender.isEmpty())lines.append(sourceLabel(entry));
            if (detailed || (entry.kind != "RX" && entry.kind != "TX") || !entry.valid) {
                const auto title = entry.title + (entry.detail.isEmpty() ? QString() : QStringLiteral(" · ") + entry.detail);
                if (!title.isEmpty()) lines.append(title);
            }
            if (!entry.bytes.isEmpty()) lines.append(data(index(row), hex ? HexRole : TextRole).toString());
        }
    }
    return lines.join('\n');
}
QString EventModel::continuousText(bool hex) const
{
    QStringList lines;
    for (const auto &value : continuousEntries(hex)) lines.append(value.toMap().value("text").toString());
    return lines.join('\n');
}
QVariantList EventModel::continuousEntries(bool hex) const
{
    QVariantList result;
    for(int row=0;row<rowCount();++row){
        QStringList lines;
        const auto &entry=m_entries[row];lines.append(entry.origin=="codex" && entry.kind=="TX"?QStringLiteral("TX · Codex · 已排队"):entry.kind);
        if(!entry.sender.isEmpty())lines.append(sourceLabel(entry));
        if((entry.kind!="RX" && entry.kind!="TX") || !entry.valid)
            lines.append(entry.title+(entry.detail.isEmpty()?QString():QStringLiteral(" · ")+entry.detail));
        if(!entry.bytes.isEmpty())lines.append(data(index(row),hex?HexRole:TextRole).toString());
        result.append(QVariantMap{{"id",m_ids[row]},{"text",lines.join('\n')}});
    }
    return result;
}
