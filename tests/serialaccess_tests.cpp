#include <QtTest>
#include <QElapsedTimer>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocalSocket>
#include <QProcess>
#include <QTemporaryDir>
#include "serialaccess.h"
#include "serialworker.h"
#include "session.h"

namespace {
class TestSerial : public SerialWorker {
public:
    void open(const QVariantMap &config) override {emit opened(config.value("baud").toInt());}
    void close() override {emit closed();}
    void write(const QByteArray &) override {}
    void writeCodex(const QByteArray &bytes,const QString &sessionId,const QString &requestId) override
    {
        const auto accepted=bytes.startsWith(char(0xAA))?1:bytes.size();
        emit codexWriteResult(sessionId,requestId,accepted,bytes.size());
    }
    void inject(const QByteArray &data,int count=1)
    {
        QMetaObject::invokeMethod(this,[this,data,count]{for(int i=0;i<count;++i)emit received(data);},Qt::QueuedConnection);
    }
};
const QVariantMap port{{"port","TEST-FIXTURE"},{"baud",115200},{"dataBits",8},{"parity",0},{"stopBits",1},{"flow",0}};
void request(QLocalSocket &socket,const QString &endpoint,const QJsonObject &message)
{
    socket.connectToServer(endpoint);
    QVERIFY(socket.waitForConnected(1000));
    const auto bytes=QJsonDocument(message).toJson(QJsonDocument::Compact)+'\n';
    QCOMPARE(socket.write(bytes),bytes.size());
    socket.flush();
}
QJsonObject result(QLocalSocket &socket,int budget=5000)
{
    QByteArray bytes;QElapsedTimer timer;timer.start();
    do {
        bytes+=socket.readAll();
        const auto newline=bytes.indexOf('\n');
        if(newline>=0)return QJsonDocument::fromJson(bytes.first(newline)).object();
        QTest::qWait(5);
    }while(timer.elapsed()<budget);
    return {};
}
QJsonObject call(const QString &endpoint,const QJsonObject &message)
{
    QLocalSocket socket;request(socket,endpoint,message);return result(socket);
}

class BridgeClient : public QProcess {
    int m_id=0;
public:
    ~BridgeClient() override
    {
        if(state()!=NotRunning){closeWriteChannel();if(!waitForFinished(1000)){kill();waitForFinished(1000);}}
    }
    QJsonObject rpc(const QString &method,const QJsonObject &params={})
    {
        const int id=++m_id;
        const auto line=QJsonDocument(QJsonObject{{"jsonrpc","2.0"},{"id",id},{"method",method},{"params",params}})
            .toJson(QJsonDocument::Compact)+'\n';
        if(write(line)!=line.size())return {};
        QElapsedTimer timer;timer.start();
        while(!canReadLine() && state()!=NotRunning && timer.elapsed()<5000)QTest::qWait(5);
        const auto reply=QJsonDocument::fromJson(readLine()).object();
        return reply.value("id").toInt()==id && reply.value("jsonrpc")=="2.0"?reply.value("result").toObject():QJsonObject{};
    }
    QJsonObject tool(const QString &name,const QJsonObject &args={})
    {
        const auto contents=rpc("tools/call",{{"name",name},{"arguments",args}}).value("content").toArray();
        if(contents.isEmpty())return {};
        return QJsonDocument::fromJson(contents.first().toObject().value("text").toString().toUtf8()).object();
    }
};
}

class SerialAccessTests : public QObject {
    Q_OBJECT
private slots:
    void bridgeAuthorizationAndSingleWrite()
    {
        QTemporaryDir dir;QVERIFY(dir.isValid());
        auto *worker=new TestSerial;Session session(nullptr,false,worker);
        SerialAccess access(&session);
        BridgeClient bridge;
        bridge.start(QString::fromUtf8(SERIALSTUDIO_TEST_APP),{"--mcp-bridge","--config-dir",dir.path()});
        QVERIFY2(bridge.waitForStarted(5000),qPrintable(bridge.errorString()));
        QCOMPARE(bridge.rpc("initialize",{{"protocolVersion","2025-06-18"}}).value("protocolVersion").toString(),QString("2025-06-18"));
        bridge.write("{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}\n");
        const auto tools=bridge.rpc("tools/list").value("tools").toArray();
        QStringList names;for(const auto &tool:tools)names.append(tool.toObject().value("name").toString());
        QCOMPARE(names,QStringList({"list_sessions","read_events","wait_events","send_serial"}));
        QCOMPARE(bridge.tool("list_sessions").value("status").toString(),QString("app_unavailable"));
        QVERIFY2(access.listen(dir.path()),qPrintable(access.error()));
        QCOMPARE(bridge.tool("list_sessions").value("status").toString(),QString("not_connected"));
        QVERIFY(session.openPort(port));QTRY_VERIFY(session.connected());
        const auto id=session.sessionId();
        QSignalSpy writes(&session,&Session::requestCodexWrite);
        QJsonObject send{{"sessionId",id},{"text",QStringLiteral("读")},{"format","text"},{"ending","crlf"}};
        auto write=[&]{return bridge.tool("send_serial",send);};
        QCOMPARE(write().value("status").toString(),QString("permission_denied"));
        QVERIFY(access.setAuthorization(id,1));
        QCOMPARE(write().value("status").toString(),QString("permission_denied"));
        QVERIFY(access.setAuthorization(id,2));
        send.insert("sessionId","wrong");
        QCOMPARE(write().value("status").toString(),QString("session_mismatch"));
        send.insert("sessionId",id);
        QCOMPARE(writes.size(),0);
        auto verifyWrite=[&](const QByteArray &expected,bool accepted){
            const auto before=writes.size();
            const auto queued=write();
            QCOMPARE(queued.value("status").toString(),QString("queued"));
            QCOMPARE(queued.value("byteCount").toInt(),expected.size());
            const auto requestId=queued.value("requestId").toString();QVERIFY(!requestId.isEmpty());
            QCOMPARE(writes.size(),before+1);
            QCOMPARE(writes.last().at(0).toByteArray(),expected);
            QCOMPARE(writes.last().at(1).toString(),id);
            QCOMPARE(writes.last().at(2).toString(),requestId);
            QJsonObject tx,local;
            QElapsedTimer timer;timer.start();
            do {
                const auto events=bridge.tool("read_events",{{"sessionId",id}}).value("events").toArray();
                for(const auto &value:events){
                    const auto event=value.toObject();
                    QVERIFY(event.value("direction")!="RX");
                    if(event.value("requestId")!=requestId)continue;
                    if(event.value("direction")=="TX")tx=event;
                    if(event.value("direction")=="SYS")local=event;
                }
            }while(local.isEmpty() && timer.elapsed()<3000);
            QCOMPARE(tx.value("origin").toString(),QString("codex"));
            QCOMPARE(tx.value("hex").toString(),QString::fromLatin1(expected.toHex()));
            QVERIFY(!local.isEmpty());
            QCOMPARE(local.value("valid").toBool(),accepted);
            QCOMPARE(writes.size(),before+1);
        };
        verifyWrite(QByteArray::fromHex("e8afbb0d0a"),true);
        send.insert("format","hex");send.insert("text","AG");send.insert("ending","lf");
        QCOMPARE(write().value("status").toString(),QString("invalid_payload"));
        send.insert("text","AA 55");
        verifyWrite(QByteArray::fromHex("aa550a"),false);
        QCOMPARE(session.rxBytes(),qulonglong(0));
        const auto cursor=bridge.tool("list_sessions").value("sessions").toArray().first().toObject().value("latestCursor");
        QTimer::singleShot(100,this,[worker]{worker->inject("board");});
        const auto rx=bridge.tool("wait_events",{{"sessionId",id},{"cursor",cursor},{"timeoutMs",2000}}).value("events").toArray();
        QCOMPARE(rx.size(),1);
        QCOMPARE(rx.first().toObject().value("direction").toString(),QString("RX"));
        QCOMPARE(rx.first().toObject().value("text").toString(),QString("board"));
        QVERIFY(access.setAuthorization(id,0));
        QCOMPARE(write().value("status").toString(),QString("permission_denied"));
        session.closePort();QTRY_VERIFY(!session.connected());
        QVERIFY(session.openPort(port));QTRY_VERIFY(session.connected());
        QCOMPARE(access.authorization(),0);
        QCOMPARE(write().value("status").toString(),QString("session_mismatch"));
        QCOMPARE(writes.size(),2);
        bridge.closeWriteChannel();QVERIFY(bridge.waitForFinished(3000));QCOMPARE(bridge.exitCode(),0);
        QVERIFY2(bridge.readAllStandardError().isEmpty(),"桥接进程产生了额外诊断");
    }

    void readWaitRotateAndRevoke()
    {
        QTemporaryDir dir;QVERIFY(dir.isValid());
        auto *worker=new TestSerial;Session session(nullptr,false,worker);
        SerialAccess access(&session);
        QVERIFY2(access.listen(dir.path()),qPrintable(access.error()));
        const auto endpoint=SerialAccess::endpoint(dir.path());
        QCOMPARE(call(endpoint,{{"op","list_sessions"}}).value("status").toString(),QString("not_connected"));
        Session otherSession(nullptr,false);SerialAccess other(&otherSession);
        QVERIFY(!other.listen(dir.path()));
        session.demo();
        QVERIFY(session.openPort(port));QTRY_VERIFY(session.connected());
        const auto id=session.sessionId();QVERIFY(!id.isEmpty());
        const auto listed=call(endpoint,{{"op","list_sessions"}}).value("sessions").toArray().first().toObject();
        QCOMPARE(listed.value("sessionId").toString(),id);
        QCOMPARE(listed.value("authorization").toString(),QString("off"));
        QJsonObject read{{"op","read_events"},{"sessionId",id}};
        QCOMPARE(call(endpoint,read).value("status").toString(),QString("permission_denied"));
        QVERIFY(!access.setAuthorization("wrong",1));QVERIFY(access.setAuthorization(id,1));
        const auto empty=call(endpoint,read);
        QCOMPARE(empty.value("status").toString(),QString("no_data"));
        QVERIFY(empty.value("events").toArray().isEmpty());
        auto wait=read;wait.insert("op","wait_events");wait.insert("timeoutMs",700);
        wait.insert("cursor",empty.value("nextCursor"));
        worker->inject("first");QTRY_VERIFY(session.rxBytes()>=5);
        auto entry=call(endpoint,wait);
        QCOMPARE(entry.value("events").toArray().first().toObject().value("text").toString(),QString("first"));
        wait.insert("cursor",entry.value("nextCursor"));wait.insert("timeoutMs",40);
        QCOMPARE(call(endpoint,wait).value("status").toString(),QString("timeout"));

        worker->inject(QByteArray(4100,'x'));QTRY_VERIFY(session.rxBytes()>=4105);
        entry=call(endpoint,wait);
        QCOMPARE(entry.value("events").toArray().first().toObject().value("size").toInt(),4100);
        QVERIFY(entry.value("events").toArray().first().toObject().value("truncated").toBool());
        worker->inject("row",1005);QTRY_VERIFY(session.rxBytes()>=7120);
        const auto rotated=call(endpoint,read);
        QCOMPARE(rotated.value("status").toString(),QString("history_rotated"));
        QVERIFY(rotated.value("hasMore").toBool());
        read.insert("cursor",rotated.value("nextCursor"));
        QCOMPARE(call(endpoint,read).value("status").toString(),QString("ok"));
        const auto current=call(endpoint,{{"op","list_sessions"}}).value("sessions").toArray().first().toObject().value("latestCursor");
        wait.insert("cursor",current);wait.insert("timeoutMs",2000);
        QLocalSocket pending;
        request(pending,endpoint,wait);QTest::qWait(130);
        QVERIFY(access.setAuthorization(id,0));
        QCOMPARE(result(pending).value("status").toString(),QString("authorization_revoked"));
        QVERIFY(access.setAuthorization(id,1));
        QLocalSocket pendingDisconnect;request(pendingDisconnect,endpoint,wait);QTest::qWait(130);
        session.closePort();
        QCOMPARE(result(pendingDisconnect).value("status").toString(),QString("disconnected"));
        QTRY_VERIFY(!session.connected());QCOMPARE(access.authorization(),0);
        QVERIFY(session.openPort(port));QTRY_VERIFY(session.connected());
        QVERIFY(session.sessionId()!=id);
        QCOMPARE(call(endpoint,read).value("status").toString(),QString("session_mismatch"));
    }
    void splitTextAndOriginalHex()
    {
        auto *worker=new TestSerial;Session session(nullptr,false,worker);
        QVERIFY(session.openPort(port));QTRY_VERIFY(session.connected());
        worker->inject(QByteArray::fromHex("e4b8"));QTRY_COMPARE(session.rxBytes(),qulonglong(2));
        worker->inject(QByteArray::fromHex("ade69687"));QTRY_COMPARE(session.rxBytes(),qulonglong(6));
        session.flushTerminalEvents();
        auto *model=session.terminal();
        QCOMPARE(model->data(model->index(0),EventModel::TextRole).toString(),QString());
        QCOMPARE(model->data(model->index(0),EventModel::HexRole).toString(),QString("E4 B8"));
        QCOMPARE(model->data(model->index(1),EventModel::TextRole).toString(),QStringLiteral("中文"));
        worker->inject(QByteArray::fromHex("e4b8"));QTRY_COMPARE(session.rxBytes(),qulonglong(8));
        session.closePort();QTRY_VERIFY(!session.connected());
        QVERIFY(session.openPort(port));QTRY_VERIFY(session.connected());
        worker->inject("A");QTRY_COMPARE(session.rxBytes(),qulonglong(9));session.flushTerminalEvents();
        QCOMPARE(model->data(model->index(model->rowCount()-1),EventModel::TextRole).toString(),QString("A"));
#ifdef Q_OS_WIN
        session.setReceiveEncoding(1);
        worker->inject(QByteArray::fromHex("d6"));QTRY_COMPARE(session.rxBytes(),qulonglong(10));
        worker->inject(QByteArray::fromHex("d0"));QTRY_COMPARE(session.rxBytes(),qulonglong(11));
        session.flushTerminalEvents();
        QCOMPARE(model->data(model->index(model->rowCount()-1),EventModel::TextRole).toString(),QStringLiteral("中"));
#endif
    }
    void byteArrayAndPayloadAgree()
    {
        Session session(nullptr,false);
        const auto value=session.inspectByteArray("static const uint8_t bytes[4] = {0xAA, 0b01010101, /* one */ 1, 0,};");
        QVERIFY(value.value("ok").toBool());QCOMPARE(value.value("size").toInt(),4);
        QCOMPARE(value.value("hex").toString(),QString("AA 55 01 00"));
        const auto payload=session.inspectPayload(value.value("hex").toString(),true,2);
        QCOMPARE(payload.value("hex").toString(),QString("AA 55 01 00 0D 0A"));
        for(const auto &bad:{"{1<<2}","{0, 256}","{0x12, val}","{1 2}","{1} this","uint8_t a[2]={1};","{/* unterminated"}){
            const auto invalid=session.inspectByteArray(QString::fromLatin1(bad));
            QVERIFY(!invalid.value("ok").toBool());QVERIFY(invalid.value("hex").toString().isEmpty());
        }
    }
};
QTEST_GUILESS_MAIN(SerialAccessTests)
#include "serialaccess_tests.moc"
