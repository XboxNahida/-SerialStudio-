#include <QtTest>
#include <QFile>
#include <QTemporaryDir>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTcpServer>
#include <QTcpSocket>
#include <QUdpSocket>
#include "session.h"

class SessionTests : public QObject {
    Q_OBJECT
private slots:
    void disconnectedGuards()
    {
        Session s(nullptr, false);
        QVERIFY(!s.connected()); QVERIFY(!s.periodic());
        QVERIFY(!s.send("00", true, 0));
        QVERIFY(!s.lastError().isEmpty());
        QVERIFY(!s.startPeriodic("00", true, 0, 100));
        QVERIFY(!s.openPort({{"port","COM1"},{"baud",0}}));
        QVERIFY(!s.busy());
        QVERIFY(!s.configureParser(3, "GG", "0D0A"));
        QVERIFY(!s.configureParser(3, "AA", ""));
    }
    void boundedModel()
    {
        EventModel model(2);
        model.append({{"1","RX","a","",{},true},{"2","RX","b","",{},true},{"3","RX","c","",{},true}});
        QCOMPARE(model.rowCount(), 2); QCOMPARE(model.dropped(), qulonglong(1));
        QCOMPARE(model.data(model.index(0), EventModel::TitleRole).toString(), QString("b"));
        model.clear(); QCOMPARE(model.rowCount(), 0);
    }
    void demoIsLabelled()
    {
        Session s(nullptr, false);
        s.demo(); QTest::qWait(150);
        QVERIFY(s.terminal()->rowCount() > 0);
        QVERIFY(s.frames()->rowCount() > 0);
        QCOMPARE(s.rxBytes(), qulonglong(0));
        QCOMPARE(s.terminal()->entries().last().kind, QStringLiteral("DEMO"));
        QVERIFY(!s.connected());
        s.clearTerminal(); QCOMPARE(s.terminal()->rowCount(), 0);
        s.clearFrames(); QCOMPARE(s.frames()->rowCount(), 0);
    }
    void logExport()
    {
        Session s(nullptr, false);
        QTemporaryDir directory(QCoreApplication::applicationDirPath() + "/log-test-XXXXXX");
        QVERIFY(directory.isValid());
        s.demo();
        const QString path = directory.path() + "/events.jsonl";
        QVERIFY(s.saveLog(QUrl::fromLocalFile(path)));
        QFile file(path); QVERIFY(file.open(QIODevice::ReadOnly));
        auto obj = QJsonDocument::fromJson(file.readLine()).object();
        QCOMPARE(obj.value("source").toString(), QStringLiteral("DEMO"));
        QVERIFY(obj.value("title").toString().contains(QStringLiteral("离线演示")));
        QVERIFY(!obj.value("hex").toString().isEmpty());
        QVERIFY(!s.saveLog(QUrl("https://example.invalid/log")));
    }
    void serverDisconnectCancelsCapture()
    {
        QTcpServer reservation;QVERIFY(reservation.listen(QHostAddress::LocalHost));const auto port=reservation.serverPort();reservation.close();
        Session s(nullptr,false);QTemporaryDir dir;QVERIFY(dir.isValid());
        QVERIFY(s.openNetwork({{"mode",1},{"host","127.0.0.1"},{"port",port}}));QTRY_VERIFY(s.connected());
        QTcpSocket peer;peer.connectToHost(QHostAddress::LocalHost,port);QTRY_VERIFY(s.writable());
        const auto output=dir.filePath("capture.bin");QVERIFY(s.analysis()->beginCapture(QUrl::fromLocalFile(output)));
        peer.write("first\n");QTRY_VERIFY(s.analysis()->captured()>0);
        peer.disconnectFromHost();QTRY_VERIFY(!s.writable());
        QVERIFY(!s.analysis()->capturing());QVERIFY(!QFile::exists(output));
        s.closePort();QTRY_VERIFY(!s.connected());
    }
    void tcpListeningAndPeerStates()
    {
        Session session(nullptr,false);
        QVERIFY(session.openNetwork({{"mode",1},{"host","127.0.0.1"},{"port",0}}));
        QTRY_VERIFY(session.connected());
        QVERIFY(!session.busy()); QVERIFY(!session.writable()); QVERIFY(session.networkLocalPort()>0);
        QVERIFY(session.status().contains(QStringLiteral("等待对端")));
        const auto port=quint16(session.networkLocalPort());
        QTcpSocket first; first.connectToHost(QHostAddress::LocalHost,port);
        QTRY_VERIFY(session.writable());
        QVERIFY(session.status().contains(QStringLiteral("对端已接入")));
        first.write("first\n");QTRY_VERIFY(session.lastReceiveMs()>0);
        first.disconnectFromHost();QTRY_VERIFY(!session.writable());
        QVERIFY(session.connected());QCOMPARE(session.networkLocalPort(),int(port));QCOMPARE(session.lastReceiveMs(),qint64(0));
        QTcpSocket second;second.connectToHost(QHostAddress::LocalHost,port);
        QTRY_VERIFY(session.writable());QCOMPARE(session.lastReceiveMs(),qint64(0));
        session.closePort();QVERIFY(session.networkClosing());QVERIFY(!session.writable());
        QTRY_VERIFY(!session.busy());QVERIFY(!session.connected());QVERIFY(!session.networkClosing());
        QCOMPARE(session.networkLocalPort(),0);
    }
    void udpDatagramSourceBridgeAndExport()
    {
        QUdpSocket target, other;
        QVERIFY(target.bind(QHostAddress::LocalHost,0));QVERIFY(other.bind(QHostAddress::LocalHost,0));
        Session session(nullptr,false);
        QVERIFY(session.configureParser(3,"AA55","0D0A"));
        QSignalSpy bridged(&session,&Session::frameReceived);
        const QVariantMap config{{"mode",2},{"host","127.0.0.1"},{"port",target.localPort()},{"bind","127.0.0.1"},{"localPort",0}};
        QVERIFY(session.openNetwork(config));QTRY_VERIFY(session.writable());
        QVERIFY(session.networkLocalPort()>0);QCOMPARE(session.lastReceiveMs(),qint64(0));
        const auto port=quint16(session.networkLocalPort());
        const auto first=QByteArray::fromHex("aa5501"), last=QByteArray::fromHex("020d0a"), packet=first+last;
        QCOMPARE(target.writeDatagram(first,QHostAddress::LocalHost,port),qint64(first.size()));
        QCOMPARE(target.writeDatagram(last,QHostAddress::LocalHost,port),qint64(last.size()));
        QTRY_COMPARE(session.terminal()->rowCount(),2);QVERIFY(bridged.isEmpty());
        QCOMPARE(other.writeDatagram(packet,QHostAddress::LocalHost,port),qint64(packet.size()));
        QTRY_COMPARE(session.terminal()->rowCount(),3);QVERIFY(bridged.isEmpty());
        QCOMPARE(target.writeDatagram(packet,QHostAddress::LocalHost,port),qint64(packet.size()));
        QTRY_COMPARE(session.terminal()->rowCount(),4);
        QCOMPARE(bridged.size(),1);QCOMPARE(bridged[0][0].toByteArray(),packet);
        const auto &lastFrame=session.frames()->entries().last();
        QCOMPARE(lastFrame.bytes,packet);QCOMPARE(lastFrame.payloadOffset,2);QCOMPARE(lastFrame.payloadLength,2);
        const auto &record=session.terminal()->entries();
        const auto targetEndpoint=QStringLiteral("127.0.0.1:%1").arg(target.localPort());
        const auto otherEndpoint=QStringLiteral("127.0.0.1:%1").arg(other.localPort());
        QCOMPARE(record[2].sender,otherEndpoint);QVERIFY(record[2].datagram);QVERIFY(!record[2].fromTarget);
        QCOMPARE(record[3].sender,targetEndpoint);QVERIFY(record[3].fromTarget);
        QTemporaryDir directory;QVERIFY(directory.isValid());
        const auto filePath=directory.filePath("udp.jsonl");
        QVERIFY(session.saveLog(QUrl::fromLocalFile(filePath)));
        QFile output(filePath);QVERIFY(output.open(QIODevice::ReadOnly));
        QJsonObject entry;
        for(int i=0;i<3;++i)entry=QJsonDocument::fromJson(output.readLine()).object();
        QCOMPARE(entry.value("senderEndpoint").toString(),otherEndpoint);
        QVERIFY(entry.contains("fromConfiguredTarget"));QVERIFY(!entry.value("fromConfiguredTarget").toBool());
        entry=QJsonDocument::fromJson(output.readLine()).object();
        QCOMPARE(entry.value("senderEndpoint").toString(),targetEndpoint);QVERIFY(entry.value("fromConfiguredTarget").toBool());
        QVERIFY(session.lastReceiveMs()>0);session.closePort();QTRY_VERIFY(!session.connected());
        QVERIFY(session.openNetwork(config));QTRY_VERIFY(session.writable());QCOMPARE(session.lastReceiveMs(),qint64(0));
    }
    void sessionIdExpiresWhenTransportIsClosed()
    {
        Session session(nullptr,false);
        QVERIFY(session.sessionId().isEmpty());
        const QVariantMap config{{"mode",1},{"host","127.0.0.1"},{"port",0}};
        QVERIFY(session.openNetwork(config));QTRY_VERIFY(session.connected());
        const auto first=session.sessionId();QVERIFY(!first.isEmpty());
        session.closePort();QVERIFY(session.sessionId().isEmpty());QTRY_VERIFY(!session.connected());
        QVERIFY(session.openNetwork(config));QTRY_VERIFY(session.connected());
        QVERIFY(!session.sessionId().isEmpty());QVERIFY(session.sessionId()!=first);
    }
};
QTEST_GUILESS_MAIN(SessionTests)
#include "session_tests.moc"
