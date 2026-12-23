#include "serialaccess.h"
#include "session.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocalSocket>
#include <QRegularExpression>
#include <QUuid>
#include <QDeadlineTimer>
#include <cmath>

namespace {
constexpr int MaxRequest=1024*1024;
constexpr int MaxClients=16;
qint64 now(){return QDateTime::currentMSecsSinceEpoch();}
QJsonObject status(const char *code,const QString &message={})
{
    QJsonObject result{{"status",QLatin1String(code)}};
    if(!message.isEmpty())result.insert("message",message);
    return result;
}
int boundedInt(const QJsonValue &value,int fallback,int minimum,int maximum)
{
    if(value.isUndefined())return fallback;
    const auto number=value.toDouble(-1);
    return number>=minimum && number<=maximum && std::floor(number)==number ? int(number) : -1;
}
}

SerialAccess::SerialAccess(Session *session,QObject *parent):QObject(parent),m_session(session)
{
    m_server.setSocketOptions(QLocalServer::UserAccessOption);
    m_server.setMaxPendingConnections(MaxClients);
    connect(&m_server,&QLocalServer::newConnection,this,&SerialAccess::acceptClients);
    connect(&m_poll,&QTimer::timeout,this,&SerialAccess::poll);
    m_poll.setInterval(50);
    connect(session,&Session::stateChanged,this,[this]{
        if(!m_grantedSession.isEmpty() && liveSession()!=m_grantedSession){
            m_grantedSession.clear();m_authorization=0;++m_grant;emit changed();poll();
        }
    });
}
SerialAccess::~SerialAccess()
{
    m_server.close();
    for(auto *socket:m_clients.keys()){socket->disconnect(this);socket->abort();}
}
QString SerialAccess::endpoint(const QString &directory)
{
    const QFileInfo info(QDir(directory).absolutePath());
    auto path=info.canonicalFilePath();
    if(path.isEmpty())path=info.absoluteFilePath();
#ifdef Q_OS_WIN
    path=path.toCaseFolded();
#endif
    return QStringLiteral("serialstudio-mcp-")+QString::fromLatin1(QCryptographicHash::hash(path.toUtf8(),QCryptographicHash::Sha256).toHex().left(32));
}
bool SerialAccess::listen(const QString &directory)
{
    if(directory.isEmpty() || !QDir().mkpath(directory)){
        m_error=QStringLiteral("无法建立本机 Codex 接口目录");emit changed();return false;
    }
    m_lock=std::make_unique<QLockFile>(QDir(directory).filePath("serial-access.lock"));
    if(!m_lock->tryLock(0)){
        m_lock.reset();m_error=QStringLiteral("同一配置目录已有工作台提供 Codex 接口");emit changed();return false;
    }
#ifndef Q_OS_WIN
    // Windows 命名管道随进程结束释放；Unix 只有取得实例锁后才处理残留套接字。
    QLocalServer::removeServer(endpoint(directory));
#endif
    if(!m_server.listen(endpoint(directory))){
        m_error=m_server.errorString();m_lock.reset();emit changed();return false;
    }
    m_error.clear();emit changed();return true;
}
QString SerialAccess::liveSession() const
{return m_session->writable() && m_session->transport()==0 ? m_session->sessionId() : QString();}
bool SerialAccess::setAuthorization(const QString &sessionId,int mode)
{
    if(!listening() || sessionId.isEmpty() || sessionId!=liveSession() || mode<0 || mode>2)return false;
    if(m_authorization==mode && m_grantedSession==sessionId)return true;
    m_authorization=mode;m_grantedSession=mode?sessionId:QString();++m_grant;emit changed();poll();return true;
}
void SerialAccess::acceptClients()
{
    while(auto *socket=m_server.nextPendingConnection()){
        if(m_clients.size()>=MaxClients){socket->abort();socket->deleteLater();continue;}
        socket->setReadBufferSize(MaxRequest+1);
        m_clients.insert(socket,Client{{},{},now()+3000,0,false});
        connect(socket,&QLocalSocket::readyRead,this,[this,socket]{readRequest(socket);});
        connect(socket,&QLocalSocket::disconnected,this,[this,socket]{m_clients.remove(socket);socket->deleteLater();});
        if(socket->bytesAvailable()>0)readRequest(socket);
    }
    if(!m_clients.isEmpty() && !m_poll.isActive())m_poll.start();
}
void SerialAccess::answer(QLocalSocket *socket,const QJsonObject &result)
{
    auto it=m_clients.find(socket);
    if(it==m_clients.end() || it->responding)return;
    it->responding=true;
    socket->write(QJsonDocument(result).toJson(QJsonDocument::Compact)+'\n');
    socket->disconnectFromServer();
    // 不允许本地客户端长期占用未读的回复。
    QTimer::singleShot(4000,socket,[socket]{if(socket->state()!=QLocalSocket::UnconnectedState)socket->abort();});
}
void SerialAccess::readRequest(QLocalSocket *socket)
{
    auto it=m_clients.find(socket);
    if(it==m_clients.end() || it->responding)return;
    if(it->waiting){answer(socket,status("invalid_request"));return;}
    it->input+=socket->readAll();
    if(it->input.size()>MaxRequest){answer(socket,status("request_too_large"));return;}
    const auto end=it->input.indexOf('\n');
    if(end<0)return;
    const auto doc=QJsonDocument::fromJson(it->input.first(end));
    if(!doc.isObject() || !it->input.sliced(end+1).trimmed().isEmpty()){answer(socket,status("invalid_request"));return;}
    const auto request=doc.object();
    const auto result=dispatch(request);
    if(request.value("op")=="wait_events" && result.value("status")=="no_data"){
        const auto timeout=boundedInt(request.value("timeoutMs"),10000,0,25000);
        if(timeout<0){answer(socket,status("invalid_timeout"));return;}
        if(timeout==0){answer(socket,status("timeout"));return;}
        // 保留原游标；读与等待之间到达的记录由同一序列判断。
        it=m_clients.find(socket);
        if(it==m_clients.end())return;
        it->waiting=true;it->request=request;it->grant=m_grant;it->deadline=now()+timeout;
        return;
    }
    answer(socket,result);
}
void SerialAccess::poll()
{
    if(m_clients.isEmpty()){m_poll.stop();return;}
    for(auto *socket:m_clients.keys()){
        const auto it=m_clients.constFind(socket);
        if(it==m_clients.cend())continue;
        const auto client=it.value();
        if(client.responding)continue;
        if(!client.waiting){
            if(client.deadline<=now())answer(socket,status("request_timeout"));
            continue;
        }
        if(liveSession()!=client.request.value("sessionId").toString()){answer(socket,status("disconnected"));continue;}
        if(m_authorization==0 || m_grant!=client.grant){answer(socket,status("authorization_revoked"));continue;}
        const auto result=dispatch(client.request,true);
        if(result.value("status")!="no_data")answer(socket,result);
        else if(now()>=client.deadline){auto timed=result;timed.insert("status","timeout");answer(socket,timed);}
    }
}
QJsonObject SerialAccess::dispatch(const QJsonObject &request,bool waiting)
{
    const auto op=request.value("op").toString(),id=liveSession();
    if(op=="list_sessions"){
        QJsonArray sessions;
        if(!id.isEmpty()){
            QJsonObject item{{"sessionId",id},{"port",m_session->portName()},{"baud",m_session->serialBaud()},{"connected",true},
                             {"authorization",m_authorization==2?"read_write":m_authorization==1?"read":"off"}};
            if(m_authorization>0){m_session->flushTerminalEvents();item.insert("latestCursor",m_session->terminal()->latestId());}
            sessions.append(item);
        }
        return {{"status",id.isEmpty()?"not_connected":"ok"},{"sessions",sessions}};
    }
    if(op!="read_events" && op!="wait_events" && op!="send_serial")return status("unknown_tool");
    const auto selected=request.value("sessionId").toString();
    if(selected.isEmpty())return status("session_required");
    if(id.isEmpty())return status(waiting?"disconnected":"not_connected");
    if(selected!=id)return status("session_mismatch");
    if(m_authorization==0 || m_grantedSession!=id)return status(waiting?"authorization_revoked":"permission_denied");
    if(op=="send_serial"){
        if(m_authorization!=2)return status("permission_denied");
        const auto text=request.value("text"),format=request.value("format"),ending=request.value("ending");
        const int endingIndex=QStringList{"none","lf","crlf","cr"}.indexOf(ending.toString());
        if(!text.isString() || (format!="text" && format!="hex") || endingIndex<0)return status("invalid_payload");
        QByteArray bytes;QString error;
        if(!encodeSerialPayload(text.toString(),format=="hex",endingIndex,&bytes,&error))return status("invalid_payload",error);
        const auto requestId=QUuid::createUuid().toString(QUuid::WithoutBraces);
        if(!m_session->sendCodexBytes(bytes,requestId))return status("not_queued");
        m_session->flushTerminalEvents();
        return {{"status","queued"},{"requestId",requestId},{"byteCount",bytes.size()},
                {"message","应用已排队一次。查看同一 requestId 的本机队列结果；板端应答另看 RX。"}};
    }
    if(op=="wait_events" && boundedInt(request.value("timeoutMs"),10000,0,25000)<0)return status("invalid_timeout");
    return readEvents(request);
}
QJsonObject SerialAccess::readEvents(const QJsonObject &request)
{
    const int limit=boundedInt(request.value("limit"),16,1,32);
    const auto cursor=request.value("cursor");
    if(limit<0 || (!cursor.isUndefined() && !cursor.isString()))return status("invalid_cursor_or_limit");
    m_session->flushTerminalEvents();
    auto *model=m_session->terminal();
    const auto initial=m_session->sessionStartSequence();
    const auto latest=model->sequence();
    auto from=initial;
    if(!cursor.toString().isEmpty()){
        static const QRegularExpression digits(QStringLiteral("^[0-9]{1,20}$"));
        bool ok=false;from=cursor.toString().toULongLong(&ok);
        if(!ok || !digits.match(cursor.toString()).hasMatch() || from<initial || from>latest)return status("invalid_cursor");
    }
    const bool rotated=from<model->firstRetained()-1;
    auto next=qMax(from,model->firstRetained()-1);
    QJsonArray events;
    const auto &entries=model->entries();
    for(int row=0;row<model->rowCount();++row){
        const auto key=model->idAt(row);const auto sequence=key.toULongLong();
        if(sequence<=next)continue;
        const auto &event=entries.at(row);
        if(events.size()>=limit)break;
        next=sequence;
        if(event.session!=request.value("sessionId").toString() || event.kind=="DEMO")continue;
        events.append(QJsonObject{{"cursor",key},{"time",event.time.toString(Qt::ISODateWithMs)},
            {"direction",event.kind},{"title",event.title},{"detail",event.detail},{"origin",event.origin.isEmpty()?"app":event.origin},
            {"requestId",event.request},{"hex",QString::fromLatin1(event.bytes.toHex())},
            {"text",model->data(model->index(row),EventModel::TextRole).toString()},
            {"size",qint64(event.originalSize)},{"truncated",event.truncated},{"valid",event.valid},{"demo",false}});
    }
    return {{"status",rotated?"history_rotated":events.isEmpty()?"no_data":"ok"},
            {"events",events},{"nextCursor",QString::number(next)},{"hasMore",next<latest},
            {"skippedByUiQueue",QString::number(m_session->skippedTerminalEvents())}};
}
