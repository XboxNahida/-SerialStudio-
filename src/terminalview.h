#pragma once
#include <QQuickPaintedItem>
#include <QPointer>
#include <QTimer>
#include "terminalscreen.h"

class TerminalView : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(TerminalScreen* screen READ screen WRITE setScreen NOTIFY screenChanged)
    Q_PROPERTY(int fontPixelSize READ fontPixelSize WRITE setFontPixelSize NOTIFY fontPixelSizeChanged)
    Q_PROPERTY(bool lightTheme READ lightTheme WRITE setLightTheme NOTIFY lightThemeChanged)
    Q_PROPERTY(bool readOnly READ readOnly WRITE setReadOnly NOTIFY readOnlyChanged)
    Q_PROPERTY(int searchMatchCount READ searchMatchCount NOTIFY searchMatchesChanged)
    Q_PROPERTY(int searchMatchIndex READ searchMatchIndex NOTIFY searchMatchesChanged)
    Q_PROPERTY(QString preeditText READ preeditText NOTIFY preeditTextChanged)
public:
    explicit TerminalView(QQuickItem *parent=nullptr);
    TerminalScreen *screen() const {return m_screen;}
    void setScreen(TerminalScreen *screen);
    int fontPixelSize() const {return m_font.pixelSize();}
    void setFontPixelSize(int size);
    bool lightTheme() const {return m_lightTheme;}
    void setLightTheme(bool light);
    bool readOnly() const {return m_readOnly;}
    void setReadOnly(bool readOnly);
    int searchMatchCount() const {return int(m_matches.size());}
    int searchMatchIndex() const {return m_matchIndex;}
    QString preeditText() const {return m_preedit;}
    void paint(QPainter *painter) override;
    Q_INVOKABLE void copy();
    Q_INVOKABLE void paste();
    Q_INVOKABLE bool confirmPaste(QString text,bool removeTrailingNewlines);
    Q_INVOKABLE void cancelPaste();
    Q_INVOKABLE void findText(const QString &query);
    Q_INVOKABLE void findNext(bool backwards=false);
    Q_INVOKABLE void clearSearch();
    Q_INVOKABLE void backToLive();
signals:
    void screenChanged();
    void fontPixelSizeChanged();
    void lightThemeChanged();
    void readOnlyChanged();
    void searchMatchesChanged();
    void preeditTextChanged();
    void searchRequested();
    void pastePreviewRequested(const QString &text);
    void pasteRejected(const QString &reason);
    void fontZoomRequested(int size);
protected:
    void geometryChange(const QRectF&,const QRectF&) override;
    void keyPressEvent(QKeyEvent*) override;
    void focusOutEvent(QFocusEvent*) override;
    void inputMethodEvent(QInputMethodEvent*) override;
    QVariant inputMethodQuery(Qt::InputMethodQuery) const override;
    void mousePressEvent(QMouseEvent*) override;
    void mouseMoveEvent(QMouseEvent*) override;
    void wheelEvent(QWheelEvent*) override;
private:
    void resizeScreen();
    QPoint cellAt(QPointF point) const;
    QRectF cursorRectangle() const;
    void setPreedit(const QString &text,int cursor,bool cursorVisible);
    void refreshMatches(bool rebuild,bool scrollToMatch);
    void revealMatch();
    QPointer<TerminalScreen> m_screen;
    QFont m_font;
    qreal m_cellWidth=9,m_cellHeight=19,m_ascent=15;
    QPoint m_start{-1,-1},m_end{-1,-1};
    qint64 m_selectionTop=0;
    bool m_lightTheme=false,m_readOnly=false,m_pastePending=false;
    QString m_preedit,m_query;
    int m_preeditCursor=0,m_zoomWheelDelta=0,m_matchIndex=-1;
    bool m_preeditCursorVisible=true,m_rebuildMatches=false;
    qint64 m_matchesLiveTop=0;
    QList<TerminalScreen::Match> m_matches;
    QTimer m_searchRefresh;
};
