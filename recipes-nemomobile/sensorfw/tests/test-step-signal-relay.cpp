#include <QtCore/QCoreApplication>
#include <QtCore/QElapsedTimer>
#include <QtCore/QEventLoop>
#include <QtCore/QPair>
#include <QtCore/QTimer>
#include <QtCore/QVector>
#include <QtDBus/QDBusConnection>
#include <QtDBus/QDBusMessage>
#include <QtDBus/QDBusMetaType>
#include <QtDBus/QDBusPendingCallWatcher>
#include <QtDBus/QDBusPendingReply>
#include <cstdio>

#include "datatypes/timedunsigned.h"
#include "datatypes/unsigned.h"
#include "stepcountersensor_a.h"

class RelayChannel : public QObject
{
    Q_OBJECT
    Q_PROPERTY(Unsigned steps READ steps)

public:
    Unsigned steps() const
    {
        return Unsigned(m_value);
    }

    void publish(quint64 timestamp, quint32 value)
    {
        m_value = TimedUnsigned(timestamp, value);
        emit StepCounterChanged(Unsigned(m_value));
    }

signals:
    void StepCounterChanged(const Unsigned &value);

private:
    TimedUnsigned m_value;
};

class RelayReceiver : public QObject
{
    Q_OBJECT

public:
    QVector<QPair<qulonglong, quint32>> values;

public slots:
    void onStepCounterChanged(const Unsigned &value)
    {
        values.append(qMakePair(
            value.UnsignedData().timestamp_,
            value.UnsignedData().value_));
    }
};

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    if (!qDBusRegisterMetaType<Unsigned>())
        return 1;

    RelayChannel channel;
    StepCounterSensorChannelAdaptor adaptor(&channel);
    RelayReceiver receiver;

    QDBusConnection service =
        QDBusConnection::sessionBus();
    if (!service.registerService(QStringLiteral(
            "org.bolide.test.StepSignalRelay")) ||
        !service.registerObject(
            QStringLiteral("/SensorManager/stepcountersensor"),
            &channel, QDBusConnection::ExportAdaptors)) {
        return 2;
    }

    QDBusConnection client = QDBusConnection::connectToBus(
        QDBusConnection::SessionBus,
        QStringLiteral("step-signal-relay-client"));
    if (!client.isConnected() ||
        !client.connect(
            QStringLiteral("org.bolide.test.StepSignalRelay"),
            QStringLiteral("/SensorManager/stepcountersensor"),
            QStringLiteral("local.StepCounterSensor"),
            QStringLiteral("StepCounterChanged"),
            &receiver, SLOT(onStepCounterChanged(Unsigned)))) {
        return 3;
    }

    const QDBusMessage introspectCall = QDBusMessage::createMethodCall(
        QStringLiteral("org.bolide.test.StepSignalRelay"),
        QStringLiteral("/SensorManager/stepcountersensor"),
        QStringLiteral("org.freedesktop.DBus.Introspectable"),
        QStringLiteral("Introspect"));
    QDBusPendingCallWatcher introspection(client.asyncCall(introspectCall));
    QEventLoop introspectionLoop;
    QTimer::singleShot(2000, &introspectionLoop, &QEventLoop::quit);
    QObject::connect(
        &introspection, &QDBusPendingCallWatcher::finished,
        &introspectionLoop, &QEventLoop::quit);
    introspectionLoop.exec();
    if (!introspection.isFinished())
        return 4;
    const QDBusPendingReply<QString> introspectionReply = introspection;
    if (introspectionReply.isError() ||
        !introspectionReply.value().contains(
            QStringLiteral("name=\"StepCounterChanged\"")) ||
        !introspectionReply.value().contains(QStringLiteral("type=\"(tu)\""))) {
        std::fprintf(
            stderr, "Step signal introspection mismatch: %s\n%s\n",
            qPrintable(introspectionReply.error().message()),
            qPrintable(introspectionReply.value()));
        return 4;
    }

    channel.publish(9984120117ULL, 72);
    channel.publish(9984720117ULL, 73);

    QElapsedTimer timer;
    timer.start();
    while (receiver.values.size() < 2 && timer.elapsed() < 2000)
        app.processEvents(QEventLoop::AllEvents, 25);

    if (receiver.values.size() != 2)
        return 5;
    if (receiver.values.at(0) != qMakePair(9984120117ULL, quint32(72)) ||
        receiver.values.at(1) != qMakePair(9984720117ULL, quint32(73))) {
        return 6;
    }

    return 0;
}

#include "test-step-signal-relay.moc"
