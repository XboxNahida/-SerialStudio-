#pragma once
#include <QHash>
#include <QJsonObject>
#include <QLocalServer>
#include <QLockFile>
#include <QTimer>
#include <memory>

class QLocalSocket;
class Session;

// 仅提供当前串口工作台会话，不持有串口，也不创建新连接。
class SerialAccess : public QObject {
    Q_OBJECT
    Q_PROPERTY(int authorization READ authorization NOTIFY changed)
    Q_PROPERTY(bool listening READ listening NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
public:
    explicit SerialAccess(Session *session,QObject *parent=nullptr);
    ~SerialAccess() override;
    bool listen(const QString &directory);
    int authorization() const {return m_authorization;}
    bool listening() const {return m_server.isListening();}
    QString error() const {return m_error;}
    Q_INVOKABLE bool setAuthorization(const QString &sessionId,int mode);
    static QString endpoint(const QString &directory);
signals:
    void changed();
private:
    struct Client {
        QByteArray input;
        QJsonObject request;
        qint64 deadline=0;
        quint64 grant=0;
        bool waiting=false,responding=false;
    };
    void acceptClients();
    void readRequest(QLocalSocket *socket);
    void answer(QLocalSocket *socket,const QJsonObject &result);
    void poll();
    QJsonObject dispatch(const QJsonObject &request,bool waiting=false);
    QJsonObject readEvents(const QJsonObject &request);
    QString liveSession() const;
    Session *m_session;
    std::unique_ptr<QLockFile> m_lock;
    QLocalServer m_server;
    QTimer m_poll;
    QHash<QLocalSocket *,Client> m_clients;
    QString m_grantedSession,m_error;
    quint64 m_grant=0;
    int m_authorization=0;
};
