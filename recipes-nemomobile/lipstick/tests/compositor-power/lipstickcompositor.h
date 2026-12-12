#ifndef LIPSTICKCOMPOSITOR_H
#define LIPSTICKCOMPOSITOR_H

#include <QDBusContext>
#include <QObject>

class BolideCompositorPowerAdaptor;
class QQuickWindow;

class LipstickCompositor : public QObject, protected QDBusContext
{
    Q_OBJECT

public:
    explicit LipstickCompositor(QQuickWindow *window);

    int acceptedUpdates() const { return m_acceptedUpdates; }
    QQuickWindow *quickWindow() const { return m_window; }

    void setUpdatesEnabled(bool enabled);

private:
    friend class BolideCompositorPowerAdaptor;

    bool acquireDisplayControl(bool traceWake);

    QQuickWindow *m_window;
    BolideCompositorPowerAdaptor *m_powerAdaptor;
    int m_acceptedUpdates;
};

#endif
