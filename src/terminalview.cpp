#include "terminalview.h"
#include <QPainter>
#include <QFontMetricsF>
#include <QGuiApplication>
#include <QClipboard>
#include <QKeyEvent>
#include <QKeySequence>
#include <QInputMethod>
#include <QInputMethodEvent>
#include <QMouseEvent>
#include <QWheelEvent>
#include <algorithm>

TerminalView::TerminalView(QQuickItem *parent):QQuickPaintedItem(parent) {
    setFlag(ItemAcceptsInputMethod,true);setFlag(ItemIsFocusScope,true);
    setAcceptedMouseButtons(Qt::LeftButton|Qt::RightButton);setActiveFocusOnTab(true);setClip(true);
    m_font=QFont("Consolas");setFontPixelSize(14);
    m_searchRefresh.setSingleShot(true);
    m_searchRefresh.setInterval(60);
    connect(&m_searchRefresh,&QTimer::timeout,this,[this]{refreshMatches(m_rebuildMatches,false);});
}
void TerminalView::setFontPixelSize(int size) {
    size=qBound(12,size,24);
    if(m_font.pixelSize()==size)return;
    m_font.setPixelSize(size);
    const QFontMetricsF metrics(m_font);m_cellWidth=metrics.horizontalAdvance('M');
    m_cellHeight=qCeil(metrics.height())+2;m_ascent=metrics.ascent()+1;
    resizeScreen();update();emit fontPixelSizeChanged();
}
void TerminalView::setScreen(TerminalScreen *screen) {
    if(m_screen==screen)return;
    if(m_screen)disconnect(m_screen,nullptr,this,nullptr);
    m_screen=nullptr;cancelPaste();clearSearch();
    if(!m_preedit.isEmpty() && hasActiveFocus())QGuiApplication::inputMethod()->reset();
    setPreedit({},0,true);
    m_screen=screen;
    m_start=m_end=QPoint(-1,-1);
    if(screen){
        screen->setLightTheme(m_lightTheme);
        connect(screen,&TerminalScreen::changed,this,[this]{
            if(!m_query.isEmpty() && !m_searchRefresh.isActive())m_searchRefresh.start();
            if(hasActiveFocus())QGuiApplication::inputMethod()->update(Qt::ImCursorRectangle);
            update();
        });
        connect(screen,&TerminalScreen::contentsReset,this,[this]{
            m_start=m_end=QPoint(-1,-1);m_matches.clear();m_matchIndex=-1;m_rebuildMatches=true;
            emit searchMatchesChanged();update();
        });
        connect(screen,&QObject::destroyed,this,[this]{
            cancelPaste();clearSearch();setPreedit({},0,true);emit screenChanged();update();
        });
    }
    resizeScreen();update();emit screenChanged();
}
void TerminalView::setLightTheme(bool light) {
    if(m_lightTheme==light)return;
    m_lightTheme=light;
    if(m_screen)m_screen->setLightTheme(light);
    emit lightThemeChanged();update();
}
void TerminalView::setReadOnly(bool readOnly) {
    if(m_readOnly==readOnly)return;
    m_readOnly=readOnly;
    if(readOnly){
        cancelPaste();
        if(!m_preedit.isEmpty() && hasActiveFocus())QGuiApplication::inputMethod()->reset();
        setPreedit({},0,true);
    }
    if(hasActiveFocus())QGuiApplication::inputMethod()->update(Qt::ImEnabled|Qt::ImCursorRectangle);
    emit readOnlyChanged();update();
}
void TerminalView::geometryChange(const QRectF &now,const QRectF &before) {
    QQuickPaintedItem::geometryChange(now,before);resizeScreen();
}
void TerminalView::resizeScreen() {
    if(m_screen && width()>0 && height()>0)m_screen->resize(int((width()-12)/m_cellWidth),int((height()-10)/m_cellHeight));
}
void TerminalView::paint(QPainter *painter) {
    painter->fillRect(boundingRect(),m_screen?m_screen->background():QColor(m_lightTheme?"#f7fafc":"#0d1723"));
    if(!m_screen)return;
    painter->setRenderHint(QPainter::TextAntialiasing);painter->setFont(m_font);
    QPoint first=m_start,last=m_end;
    if(first.y()>last.y()||(first.y()==last.y()&&first.x()>last.x()))std::swap(first,last);
    const auto top=m_screen->viewportTop();
    const auto accent=QColor(m_lightTheme?"#008873":"#51dbc3");
    const auto selectionTint=QColor(accent.red(),accent.green(),accent.blue(),m_lightTheme?48:66);
    const auto findColor=QColor(m_lightTheme?"#87530c":"#ebbc79");
    const auto match=m_matchIndex<0?TerminalScreen::Match{-1,-1,-1}:m_matches.at(m_matchIndex);
    int matchEnd=match.lastColumn;
    const auto cells=m_screen->cells();
    for(const auto &entry:cells){
        const auto cell=entry.toMap();const int row=cell.value("row").toInt(),column=cell.value("column").toInt();
        QRectF rect(6+column*m_cellWidth,5+row*m_cellHeight,cell.value("width").toInt()*m_cellWidth,m_cellHeight);
        const qint64 selectionRow=row+top-m_selectionTop;
        const bool selected=first.x()>=0 && selectionRow>=first.y() && selectionRow<=last.y() &&
            (selectionRow!=first.y()||column+cell.value("width").toInt()>first.x())&&(selectionRow!=last.y()||column<=last.x());
        painter->fillRect(rect,cell.value("background").value<QColor>());
        if(selected)painter->fillRect(rect,selectionTint);
        if(top+row==match.row && column==match.lastColumn)matchEnd=column+cell.value("width").toInt()-1;
        auto font=m_font;font.setBold(cell.value("bold").toBool());font.setItalic(cell.value("italic").toBool());
        font.setUnderline(cell.value("underline").toBool());painter->setFont(font);
        painter->setPen(cell.value("foreground").value<QColor>());
        painter->drawText(QPointF(rect.x(),rect.y()+m_ascent),cell.value("text").toString());
    }
    if(match.row>=top && match.row<top+m_screen->rows()){
        painter->setPen(findColor);
        painter->drawRect(QRectF(6+match.firstColumn*m_cellWidth,5+(match.row-top)*m_cellHeight,
            (matchEnd-match.firstColumn+1)*m_cellWidth-1,m_cellHeight-1));
    }
    if(!m_readOnly && m_screen->cursorVisible()){
        const auto cursor=cursorRectangle();
        painter->setPen(hasActiveFocus()?accent:m_screen->foreground());
        if(m_preedit.isEmpty()){
            painter->drawRect(cursor.adjusted(0,0,-1,-1));
        }else if(hasActiveFocus()){
            painter->setFont(m_font);
            const QFontMetricsF metrics(m_font);
            const qreal caret=metrics.horizontalAdvance(m_preedit.left(m_preeditCursor));
            const qreal maximum=qMax(qreal(0),width()-cursor.left()-5);
            const qreal shift=qMax(qreal(0),caret-maximum+1);
            const qreal preeditWidth=qMin(maximum,metrics.horizontalAdvance(m_preedit)+1);
            const QRectF area(cursor.x(),cursor.y(),preeditWidth,cursor.height());
            painter->save();painter->setClipRect(area);
            painter->fillRect(area,m_screen->background());painter->fillRect(area,selectionTint);
            painter->setPen(m_screen->foreground());
            painter->drawText(QPointF(area.x()-shift,area.y()+m_ascent),m_preedit);
            painter->setPen(accent);painter->drawLine(area.bottomLeft(),area.bottomRight());
            if(m_preeditCursorVisible)painter->drawLine(QPointF(area.x()+caret-shift,area.top()),QPointF(area.x()+caret-shift,area.bottom()));
            painter->restore();
        }
    }
}
void TerminalView::keyPressEvent(QKeyEvent *event) {
    if(!m_screen)return;
    if(event->key()==Qt::Key_Control||event->key()==Qt::Key_Shift||event->key()==Qt::Key_Alt||event->key()==Qt::Key_Meta){event->accept();return;}
    if(event->modifiers().testFlag(Qt::ControlModifier)&&event->modifiers().testFlag(Qt::ShiftModifier)){
        if(event->key()==Qt::Key_C){copy();event->accept();return;}
        if(event->key()==Qt::Key_V){paste();event->accept();return;}
        if(event->key()==Qt::Key_F){emit searchRequested();event->accept();return;}
    }
    if(m_readOnly || m_pastePending){
        if(m_readOnly && event->matches(QKeySequence::Copy))copy();
        if(m_readOnly && event->key()==Qt::Key_PageUp)m_screen->scroll(m_screen->rows()-1);
        if(m_readOnly && event->key()==Qt::Key_PageDown)m_screen->scroll(-m_screen->rows()+1);
        if(event->key()==Qt::Key_Tab || event->key()==Qt::Key_Backtab){event->ignore();return;}
        event->accept();return;
    }
    m_start=m_end=QPoint(-1,-1);m_screen->key(event->key(),int(event->modifiers()),event->text());event->accept();
}
void TerminalView::focusOutEvent(QFocusEvent *event) {
    QQuickPaintedItem::focusOutEvent(event);
    setPreedit({},0,true);update();
}
void TerminalView::setPreedit(const QString &text,int cursor,bool cursorVisible) {
    if(m_preedit==text && m_preeditCursor==cursor && m_preeditCursorVisible==cursorVisible)return;
    m_preedit=text;m_preeditCursor=cursor;m_preeditCursorVisible=cursorVisible;
    emit preeditTextChanged();update();
}
void TerminalView::inputMethodEvent(QInputMethodEvent *event) {
    if(m_screen && !m_readOnly && !m_pastePending){
        if(!event->commitString().isEmpty())m_screen->key(0,0,event->commitString());
        const auto text=event->preeditString();
        int cursor=int(text.size());bool cursorVisible=true;
        for(const auto &attribute:event->attributes())if(attribute.type==QInputMethodEvent::Cursor){
            cursor=qBound(0,attribute.start,int(text.size()));cursorVisible=attribute.length>0;
        }
        setPreedit(text,cursor,cursorVisible);
    }
    event->accept();
}
QRectF TerminalView::cursorRectangle() const {
    return {6+m_screen->cursorColumn()*m_cellWidth,5+m_screen->cursorRow()*m_cellHeight,m_cellWidth,m_cellHeight};
}
QVariant TerminalView::inputMethodQuery(Qt::InputMethodQuery query) const {
    if(query==Qt::ImEnabled)return m_screen && !m_readOnly && !m_pastePending;
    if(query==Qt::ImCursorRectangle && m_screen)return cursorRectangle();
    return QQuickPaintedItem::inputMethodQuery(query);
}
QPoint TerminalView::cellAt(QPointF point) const {
    return m_screen?QPoint(qBound(0,int((point.x()-6)/m_cellWidth),m_screen->columns()-1),qBound(0,int((point.y()-5)/m_cellHeight),m_screen->rows()-1)):QPoint(-1,-1);
}
void TerminalView::mousePressEvent(QMouseEvent *event) {
    forceActiveFocus();if(event->button()==Qt::LeftButton){m_selectionTop=m_screen?m_screen->viewportTop():0;m_start=m_end=cellAt(event->position());update();}event->accept();
}
void TerminalView::mouseMoveEvent(QMouseEvent *event) {
    if(event->buttons().testFlag(Qt::LeftButton) && m_screen){m_end=cellAt(event->position());m_end.ry()+=int(m_screen->viewportTop()-m_selectionTop);update();}event->accept();
}
void TerminalView::wheelEvent(QWheelEvent *event) {
    if(m_screen && event->modifiers().testFlag(Qt::ControlModifier)){
        m_zoomWheelDelta+=event->angleDelta().y();
        const int steps=m_zoomWheelDelta/120;
        m_zoomWheelDelta%=120;
        if(steps){
            const int size=qBound(12,fontPixelSize()+steps,24);
            if(size!=fontPixelSize()){setFontPixelSize(size);emit fontZoomRequested(size);}
        }
    }else if(m_screen){
        const int steps=event->pixelDelta().isNull()?event->angleDelta().y()/40:
            qRound(event->pixelDelta().y()/m_cellHeight);
        m_screen->scroll(steps);
    }
    event->accept();
}
void TerminalView::copy() {
    if(m_screen&&m_start.x()>=0){
        const auto value=m_screen->absoluteSelection(m_selectionTop+m_start.y(),m_start.x(),m_selectionTop+m_end.y(),m_end.x());
        if(!value.isEmpty())QGuiApplication::clipboard()->setText(value);
    }
}
void TerminalView::paste() {
    if(!m_screen || m_readOnly || m_pastePending)return;
    const auto value=QGuiApplication::clipboard()->text();
    if(value.isEmpty())return;
    if(value.size()>65536){emit pasteRejected(QStringLiteral("粘贴内容超过 65536 个 UTF-16 单元。"));return;}
    if(value.contains('\r') || value.contains('\n')){
        m_pastePending=true;
        emit pastePreviewRequested(value);
    }else m_screen->paste(value);
}
bool TerminalView::confirmPaste(QString text,bool removeTrailingNewlines) {
    if(!m_pastePending || !m_screen || m_readOnly)return false;
    if(text.size()>65536){emit pasteRejected(QStringLiteral("粘贴内容超过 65536 个 UTF-16 单元。"));return false;}
    if(removeTrailingNewlines)while(text.endsWith('\r') || text.endsWith('\n'))text.chop(1);
    cancelPaste();
    if(!text.isEmpty())m_screen->paste(text);
    return true;
}
void TerminalView::cancelPaste() {
    m_pastePending=false;
}
void TerminalView::findText(const QString &query) {
    if(query.trimmed().isEmpty()){clearSearch();return;}
    m_query=query;m_matchIndex=-1;
    refreshMatches(true,true);
}
void TerminalView::refreshMatches(bool rebuild,bool scrollToMatch) {
    m_searchRefresh.stop();
    if(!m_screen || m_query.isEmpty())return;
    const auto previous=m_matchIndex<0?TerminalScreen::Match{-1,-1,-1}:m_matches.at(m_matchIndex);
    const auto first=m_screen->visibleBufferStart();
    const auto start=rebuild?first:qMax(first,m_matchesLiveTop);
    if(rebuild)m_matches.clear();
    else{
        const auto keepStart=std::lower_bound(m_matches.cbegin(),m_matches.cend(),first,
            [](const TerminalScreen::Match &match,qint64 row){return match.row<row;});
        const auto keepEnd=std::lower_bound(keepStart,m_matches.cend(),start,
            [](const TerminalScreen::Match &match,qint64 row){return match.row<row;});
        m_matches=m_matches.sliced(keepStart-m_matches.cbegin(),keepEnd-keepStart);
    }
    m_matches+=m_screen->findMatches(m_query,start);
    m_matchesLiveTop=m_screen->liveTop();m_rebuildMatches=false;
    const auto same=std::find_if(m_matches.cbegin(),m_matches.cend(),[&](const auto &match){
        return match.row==previous.row && match.firstColumn==previous.firstColumn;
    });
    m_matchIndex=m_matches.isEmpty()?-1:same!=m_matches.cend()?int(same-m_matches.cbegin()):int(m_matches.size()-1);
    if(scrollToMatch)revealMatch();
    emit searchMatchesChanged();update();
}
void TerminalView::revealMatch() {
    if(m_screen && m_matchIndex>=0)m_screen->revealLine(m_matches.at(m_matchIndex).row);
}
void TerminalView::findNext(bool backwards) {
    if(m_query.isEmpty())return;
    if(m_searchRefresh.isActive())refreshMatches(m_rebuildMatches,false);
    if(m_matches.isEmpty())return;
    m_matchIndex=(m_matchIndex+(backwards?-1:1)+searchMatchCount())%searchMatchCount();
    revealMatch();emit searchMatchesChanged();update();
}
void TerminalView::clearSearch() {
    m_searchRefresh.stop();m_query.clear();m_matches.clear();m_matchIndex=-1;m_rebuildMatches=false;
    emit searchMatchesChanged();update();
}
void TerminalView::backToLive() {
    if(m_screen)m_screen->scroll(-m_screen->scrollOffset());
}
