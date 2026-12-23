#pragma once

#include <QPointer>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTimer>

class HelpRouter : public QObject {
    Q_OBJECT
    Q_PROPERTY(QQuickWindow* host READ host WRITE setHost)
    Q_PROPERTY(QQuickItem* surface MEMBER m_surface)
    Q_PROPERTY(QQuickItem* popupLayer MEMBER m_popupLayer)
    Q_PROPERTY(bool blocked READ blocked WRITE setBlocked)
    Q_PROPERTY(QString text READ text NOTIFY changed)
    Q_PROPERTY(QRectF anchor READ anchor NOTIFY changed)
public:
    explicit HelpRouter(QObject *parent=nullptr);
    QQuickWindow *host() const {return m_host;}
    void setHost(QQuickWindow *window);
    bool blocked() const {return m_blocked;}
    void setBlocked(bool blocked);
    QString text() const {return m_text;}
    QRectF anchor() const {return m_anchor;}
    Q_INVOKABLE void addTarget(QObject *target);
    Q_INVOKABLE void removeTarget(QObject *target);
    Q_INVOKABLE void dismiss();
signals:
    void changed();
protected:
    bool eventFilter(QObject *watched,QEvent *event) override;
private:
    QQuickItem *item(QObject *entry) const;
    QString description(QObject *entry) const;
    bool contains(QQuickItem *item,const QPointF &point) const;
    QObject *hoverTarget(const QPointF &point) const;
    QObject *focusTarget() const;
    bool composing() const;
    void arm(QObject *entry,bool keyboard);
    void publish();
    void focusChanged();
    QPointer<QQuickWindow> m_host;
    QPointer<QQuickItem> m_surface,m_popupLayer;
    QList<QPointer<QObject>> m_targets;
    QPointer<QObject> m_candidate,m_suppressed;
    QTimer m_delay,m_leave;
    QPointF m_cursor,m_stable;
    QRectF m_anchor;
    QString m_text;
    bool m_blocked=false,m_keyboard=false,m_tabPending=false;
};

void registerWorkbenchHelp();
