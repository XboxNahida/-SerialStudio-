#include <QtTest>
#include "terminalscreen.h"

class ScreenTests : public QObject {
    Q_OBJECT
private slots:
    void clearDisplayPreservesModesAndSendsNothing() {
        TerminalScreen screen;screen.resize(20,4);
        for(int i=0;i<10;++i)screen.feed("old\r\n");
        QVERIFY(screen.historySize()>0);
        screen.feed("\x1b[?1049h\x1b[?2004hvisible");
        QSignalSpy sent(&screen,&TerminalScreen::output);
        QVERIFY2(QMetaObject::invokeMethod(&screen,"clearDisplay"),"尚未提供仅清理显示的操作");
        QCOMPARE(screen.historySize(),0);QVERIFY(screen.alternate());QVERIFY(sent.isEmpty());
        for(int row=0;row<screen.rows();++row)QVERIFY(screen.lineText(row).isEmpty());
        screen.paste("next");QVERIFY(!sent.isEmpty());
        QByteArray bytes;for(const auto &signal:sent)bytes+=signal.first().toByteArray();
        QVERIFY(bytes.contains("\x1b[200~"));QVERIFY(bytes.contains("next"));
    }
    void cursorAndErase() {
        TerminalScreen screen;screen.resize(20,4);
        screen.feed("hello\rXY\x1b[K");
        QCOMPARE(screen.lineText(0),QString("XY"));
        screen.feed("\x1b[2;3Hok");
        QCOMPARE(screen.lineText(1),QString("  ok"));
    }
    void unicodeFragments() {
        TerminalScreen screen;screen.resize(20,4);
        const auto bytes=QStringLiteral("中文🙂").toUtf8();
        for(const auto byte:bytes)screen.feed(QByteArray(1,byte));
        QCOMPARE(screen.lineText(0),QStringLiteral("中文🙂"));
    }
    void alternateScreenAndColor() {
        TerminalScreen screen;screen.resize(20,4);screen.feed("normal");
        screen.feed("\x1b[?1049h\x1b[H\x1b[31mred");
        QVERIFY(screen.alternate());QCOMPARE(screen.lineText(0),QString("red"));
        const auto cells=screen.cells();QVERIFY(!cells.isEmpty());
        QVERIFY(cells.first().toMap().value("foreground").value<QColor>().red()>100);
        screen.feed("\x1b[?1049l");
        QVERIFY(!screen.alternate());QCOMPARE(screen.lineText(0),QString("normal"));
    }
    void resetAfterEditorLeavesNewTerminalInPrimaryBuffer() {
        TerminalScreen screen;screen.resize(20,4);
        screen.feed("old normal\x1b[?1049h\x1b[?5h\x1b[3;4Hold editor");
        QVERIFY(screen.alternate());
        screen.reset();QVERIFY(!screen.alternate());
        QCOMPARE(screen.cursorColumn(),0);QCOMPARE(screen.cursorRow(),0);
        screen.feed("new terminal");
        QCOMPARE(screen.lineText(0),QString("new terminal"));
        QVERIFY(screen.lineText(2).isEmpty());
        QCOMPARE(screen.cells().first().toMap().value("foreground").value<QColor>(),screen.foreground());
    }
    void themeChangesOldColorsWithoutChangingOutputOrAnsiSemantics() {
        TerminalScreen screen;screen.resize(20,3);
        screen.feed("D \x1b[31mA \x1b[38;2;12;34;56;48;2;78;90;123mR \x1b[0;7mI\x1b[m\r\nnext\r\nthird\r\n");
        QVERIFY(screen.historySize()>0);screen.scroll(screen.historySize());
        QCOMPARE(screen.lineText(0),QString("D A R I"));
        const auto dark=screen.cells();
        const auto foreground=[](const QVariantList &cells,int column){return cells.at(column).toMap().value("foreground").value<QColor>();};
        const auto background=[](const QVariantList &cells,int column){return cells.at(column).toMap().value("background").value<QColor>();};
        QCOMPARE(foreground(dark,0),screen.foreground());
        QCOMPARE(background(dark,0),screen.background());
        const auto row=screen.viewportTop();
        QSignalSpy sent(&screen,&TerminalScreen::output);
        screen.setLightTheme(true);
        const auto light=screen.cells();
        QCOMPARE(screen.viewportTop(),row);
        QCOMPARE(screen.lineText(0),QString("D A R I"));
        QCOMPARE(foreground(light,0),screen.foreground());
        QCOMPARE(background(light,0),screen.background());
        QVERIFY(foreground(light,0)!=foreground(dark,0));
        QVERIFY(foreground(light,2)!=foreground(dark,2));
        QCOMPARE(foreground(light,4),QColor(12,34,56));
        QCOMPARE(background(light,4),QColor(78,90,123));
        QCOMPARE(foreground(light,6),screen.background());
        QCOMPARE(background(light,6),screen.foreground());
        QVERIFY(sent.isEmpty());
    }
    void searchRetainedTextIsSeparatedByBufferAndSkipsConcealedText() {
        TerminalScreen screen;screen.resize(24,3);
        screen.feed(QStringLiteral("中文🙂 ErRoR\r\n").toUtf8());
        for(int i=0;i<8;i++)screen.feed("older filler\r\n");
        screen.feed("\x1b[8merror-hidden\x1b[0m");
        const auto start=screen.visibleBufferStart();
        const auto matches=screen.findMatches("error",start);
        QCOMPARE(matches.size(),1);
        QCOMPARE(matches[0].row,start);
        QCOMPARE(matches[0].firstColumn,7);QCOMPARE(matches[0].lastColumn,11);
        QVERIFY(screen.findMatches("error",start+1).isEmpty());
        screen.feed("\x1b[?1049h\x1b[Herror-editor");
        const auto alternate=screen.findMatches("error",start);
        QCOMPARE(alternate.size(),1);QCOMPARE(alternate[0].row,screen.liveTop());
        screen.feed("\x1b[?1049l");
        QCOMPARE(screen.findMatches("error",start).first().row,start);
    }
    void scrollbackAndKeys() {
        TerminalScreen screen;screen.resize(10,3);
        QSignalSpy sent(&screen,&TerminalScreen::output);
        screen.key(Qt::Key_Up,0,{});QVERIFY(!sent.isEmpty());
        QCOMPARE(sent.takeFirst().first().toByteArray(),QByteArray("\x1b[A"));
        screen.key(Qt::Key_C,Qt::ControlModifier,QString("c"));
        QCOMPARE(sent.takeFirst().first().toByteArray(),QByteArray(1,3));
        for(int i=0;i<10;++i)screen.feed(QByteArray::number(i)+"\r\n");
        QVERIFY(screen.historySize()>0);screen.scroll(2);QVERIFY(screen.scrollOffset()>0);
        QVERIFY(!screen.selection(0,0,1,9).isEmpty());
        screen.reset();QCOMPARE(screen.historySize(),0);
    }
};
QTEST_GUILESS_MAIN(ScreenTests)
#include "terminalscreen_tests.moc"
