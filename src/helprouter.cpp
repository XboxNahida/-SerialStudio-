#include "helprouter.h"

#include <QKeyEvent>
#include <QMouseEvent>
#include <QQmlEngine>

namespace {
bool within(const QQuickItem *item,const QQuickItem *ancestor)
{
    for(auto p=item;p;p=p->parentItem())if(p==ancestor)return true;
    return false;
}
}

void registerWorkbenchHelp()
{
    qmlRegisterType<HelpRouter>("SerialStudio.Help",1,0,"HelpRouter");
}

HelpRouter::HelpRouter(QObject *parent):QObject(parent)
{
    m_delay.setSingleShot(true);
    m_delay.setInterval(600);
    connect(&m_delay,&QTimer::timeout,this,&HelpRouter::publish);
    // 留出跨越提示与控件之间间距的时间。
    m_leave.setSingleShot(true);
    m_leave.setInterval(180);
    connect(&m_leave,&QTimer::timeout,this,[this]{dismiss();m_suppressed.clear();});
}

void HelpRouter::setHost(QQuickWindow *window)
{
    if(m_host==window)return;
    if(m_host){
        m_host->removeEventFilter(this);
        disconnect(m_host,nullptr,this,nullptr);
    }
    dismiss();m_suppressed.clear();
    m_host=window;
    if(m_host){
        m_host->installEventFilter(this);
        connect(m_host,&QQuickWindow::activeFocusItemChanged,this,&HelpRouter::focusChanged);
    }
}

void HelpRouter::setBlocked(bool blocked)
{
    m_blocked=blocked;
    if(blocked)dismiss();
}

void HelpRouter::addTarget(QObject *target)
{
    if(target && !m_targets.contains(target))m_targets.append(target);
}

void HelpRouter::removeTarget(QObject *target)
{
    if(m_candidate==target)dismiss();
    m_targets.removeAll(target);
}

void HelpRouter::dismiss()
{
    m_delay.stop();m_leave.stop();
    if(m_candidate)m_suppressed=m_candidate;
    m_candidate.clear();m_keyboard=false;
    if(!m_text.isEmpty()){m_text.clear();emit changed();}
}

QQuickItem *HelpRouter::item(QObject *entry) const
{
    return entry?qvariant_cast<QQuickItem *>(entry->property("target")):nullptr;
}

QString HelpRouter::description(QObject *entry) const
{
    const auto control=item(entry);
    if(!control || control->window()!=m_host || !control->isVisible() || control->opacity()<=0)return {};
    const auto unavailable=control->isEnabled()?QString():entry->property("unavailable").toString();
    return unavailable.isEmpty()?entry->property("description").toString():unavailable;
}

bool HelpRouter::contains(QQuickItem *control,const QPointF &point) const
{
    if(!control || !control->isVisible() || !control->contains(control->mapFromScene(point)))return false;
    for(auto p=control->parentItem();p;p=p->parentItem()){
        if(p->clip() && !p->contains(p->mapFromScene(point)))return false;
    }
    return true;
}

QObject *HelpRouter::hoverTarget(const QPointF &point) const
{
    QQuickItem *topPopup=nullptr;
    if(m_popupLayer){
        const auto children=m_popupLayer->childItems();
        for(auto child:children) {
            if(child!=m_surface && child->opacity()>0 && contains(child,point) && (!topPopup || child->z()>=topPopup->z()))
                topPopup=child;
        }
    }
    for(auto it=m_targets.crbegin();it!=m_targets.crend();++it){
        auto entry=it->data();
        const auto control=item(entry);
        if(!description(entry).isEmpty() && contains(control,point) && (!topPopup || within(control,topPopup)))return entry;
    }
    return nullptr;
}

QObject *HelpRouter::focusTarget() const
{
    const auto focus=m_host?m_host->activeFocusItem():nullptr;
    if(!focus)return nullptr;
    for(auto it=m_targets.crbegin();it!=m_targets.crend();++it){
        auto entry=it->data();
        if(within(focus,item(entry)) && !description(entry).isEmpty())return entry;
    }
    return nullptr;
}

bool HelpRouter::composing() const
{
    const auto focus=m_host?m_host->activeFocusItem():nullptr;
    return focus && (focus->property("inputMethodComposing").toBool() || !focus->property("preeditText").toString().isEmpty());
}

void HelpRouter::arm(QObject *entry,bool keyboard)
{
    if(m_candidate==entry && m_keyboard==keyboard)return;
    dismiss();
    if(!entry || entry==m_suppressed || m_blocked || composing())return;
    m_candidate=entry;m_keyboard=keyboard;m_stable=m_cursor;m_delay.start();
}

void HelpRouter::publish()
{
    if(m_blocked || composing() || !m_candidate)return;
    if((m_keyboard?focusTarget():hoverTarget(m_cursor))!=m_candidate)return;
    m_text=description(m_candidate);
    if(m_text.isEmpty())return;
    const auto control=item(m_candidate);
    m_anchor=control->mapRectToScene(QRectF(0,0,control->width(),control->height()));
    emit changed();
}

void HelpRouter::focusChanged()
{
    if(!m_tabPending){if(m_keyboard)dismiss();return;}
    m_tabPending=false;
    m_suppressed.clear();
    arm(focusTarget(),true);
}

bool HelpRouter::eventFilter(QObject *watched,QEvent *event)
{
    if(watched!=m_host)return false;
    switch(event->type()){
    case QEvent::MouseMove: {
        const auto mouse=static_cast<QMouseEvent *>(event);
        m_cursor=mouse->position();
        if(mouse->buttons()!=Qt::NoButton || m_blocked || composing()){dismiss();break;}
        if(!m_text.isEmpty() && m_surface && contains(m_surface,m_cursor)){m_leave.stop();break;}
        auto candidate=hoverTarget(m_cursor);
        if(candidate!=m_suppressed)m_suppressed.clear();
        if(!m_text.isEmpty() && !candidate && !m_keyboard){if(!m_leave.isActive())m_leave.start();break;}
        m_leave.stop();
        if(candidate==m_candidate && !m_keyboard && m_delay.isActive() &&
            (m_cursor-m_stable).manhattanLength()>4){m_stable=m_cursor;m_delay.start();}
        else arm(candidate,false);
        if(!candidate)m_suppressed.clear();
        break;
    }
    case QEvent::ShortcutOverride:
        if(!m_text.isEmpty() && static_cast<QKeyEvent *>(event)->key()==Qt::Key_Escape){event->accept();return true;}
        break;
    case QEvent::KeyPress: {
        const auto key=static_cast<QKeyEvent *>(event);
        if(key->key()==Qt::Key_Escape && !m_text.isEmpty()){dismiss();return true;}
        dismiss();m_tabPending=key->key()==Qt::Key_Tab || key->key()==Qt::Key_Backtab;
        if(m_tabPending)QTimer::singleShot(0,this,[this]{m_tabPending=false;});
        break;
    }
    case QEvent::MouseButtonPress: case QEvent::MouseButtonDblClick: case QEvent::Wheel:
    case QEvent::InputMethod: case QEvent::DragEnter: case QEvent::DragMove:
    case QEvent::WindowDeactivate: case QEvent::Move: case QEvent::Resize: case QEvent::Hide:
        dismiss();break;
    case QEvent::Leave:
        dismiss();m_suppressed.clear();break;
    default:break;
    }
    return false;
}
