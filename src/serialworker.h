#pragma once
#include <QObject>
#include <QSerialPort>
#include <QVariantMap>

class SerialWorker : public QObject {
    Q_OBJECT
public slots:
    virtual void open(const QVariantMap &config);
    virtual void close();
    virtual void write(const QByteArray &bytes);
    virtual void writeCodex(const QByteArray &bytes,const QString &sessionId,const QString &requestId);
    void setLines(bool dtr, bool rts);
    void acknowledgeReceive();
signals:
    void opened(int baud);
    void closed();
    void received(const QByteArray &bytes);
    void transmitted(qint64 count);
    void codexWriteResult(const QString &sessionId,const QString &requestId,qint64 accepted,qint64 requested);
    void fault(const QString &message);
private:
    void drain();
    qint64 enqueueWrite(const QByteArray &bytes);
    QSerialPort *m_port = nullptr;
    int m_inflight = 0;
};
