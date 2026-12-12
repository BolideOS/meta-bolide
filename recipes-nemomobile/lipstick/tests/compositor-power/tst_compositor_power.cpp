#include "bolidecompositorpoweradaptor.h"
#include "lipstickcompositor.h"

#include <QCoreApplication>
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusError>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QEventLoop>
#include <QGuiApplication>
#include <QQuickWindow>
#include <QTimer>

#include <time.h>

namespace {

const auto kRenderer = QStringLiteral("org.nemomobile.compositor");
const auto kPowerd = QStringLiteral("org.bolideos.powerd");
const auto kMce = QStringLiteral("com.nokia.mce");
const auto kPowerInterface =
    QStringLiteral("org.bolideos.Compositor.Power1");
const auto kAccessDenied =
    QStringLiteral("org.freedesktop.DBus.Error.AccessDenied");

bool waitForEvents(int milliseconds)
{
    QEventLoop loop;
    QTimer::singleShot(milliseconds, &loop, &QEventLoop::quit);
    loop.exec();
    return true;
}

QDBusMessage call(
    QDBusConnection &connection, const QString &interface,
    const QString &member, const QVariantList &arguments = {})
{
    QDBusMessage request = QDBusMessage::createMethodCall(
        kRenderer, QStringLiteral("/"), interface, member);
    request.setArguments(arguments);

    QEventLoop loop;
    QDBusPendingCallWatcher watcher(connection.asyncCall(request, 2000));
    QTimer::singleShot(2500, &loop, &QEventLoop::quit);
    QObject::connect(
        &watcher, &QDBusPendingCallWatcher::finished,
        &loop, &QEventLoop::quit);
    loop.exec();
    return watcher.isFinished() ? watcher.reply() : QDBusMessage();
}

bool boolReply(const QDBusMessage &reply)
{
    return reply.type() == QDBusMessage::ReplyMessage &&
        reply.signature() == QLatin1String("b") &&
        reply.arguments().value(0).toBool();
}

QDBusMessage acquire(QDBusConnection &connection, bool traceWake)
{
    return call(
        connection, kPowerInterface, QStringLiteral("AcquireDisplayControl"),
        QVariantList() << traceWake);
}

QDBusMessage update(QDBusConnection &connection, bool enabled)
{
    return call(
        connection, kRenderer, QStringLiteral("setUpdatesEnabled"),
        QVariantList() << enabled);
}

bool isAccessDenied(const QDBusMessage &reply)
{
    return reply.type() == QDBusMessage::ErrorMessage &&
        reply.errorName() == kAccessDenied;
}

qlonglong monotonicNanoseconds()
{
    struct timespec value;
    if (::clock_gettime(CLOCK_MONOTONIC, &value) != 0)
        return -1;
    return static_cast<qlonglong>(value.tv_sec) * 1000000000LL +
        static_cast<qlonglong>(value.tv_nsec);
}

bool emitFrame(QQuickWindow *window)
{
    return QMetaObject::invokeMethod(
        window, "frameSwapped", Qt::DirectConnection);
}

}

class LegacyAdaptor : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.nemomobile.compositor")

public:
    explicit LegacyAdaptor(LipstickCompositor *parent)
        : QDBusAbstractAdaptor(parent)
    {
    }

public Q_SLOTS:
    void setUpdatesEnabled(bool enabled)
    {
        static_cast<LipstickCompositor *>(QObject::parent())->
            setUpdatesEnabled(enabled);
    }
};

class FrameReceiver : public QObject
{
    Q_OBJECT

public:
    int count = 0;
    qlonglong timestamp = 0;

public Q_SLOTS:
    void onFramePresented(qlonglong monotonicNs)
    {
        ++count;
        timestamp = monotonicNs;
    }
};

LipstickCompositor::LipstickCompositor(QQuickWindow *window)
    : m_window(window)
    , m_powerAdaptor(new BolideCompositorPowerAdaptor(this, window))
    , m_acceptedUpdates(0)
{
    new LegacyAdaptor(this);
}

bool LipstickCompositor::acquireDisplayControl(bool traceWake)
{
    return calledFromDBus() &&
        m_powerAdaptor->acquireDisplayControl(
            connection(), message().service(), traceWake);
}

void LipstickCompositor::setUpdatesEnabled(bool enabled)
{
    if (calledFromDBus() &&
        !m_powerAdaptor->authorizeDisplayWrite(
            message().service(), enabled, true)) {
        sendErrorReply(
            QDBusError::AccessDenied,
            QStringLiteral(
                "Display updates are controlled by another D-Bus sender"));
        return;
    }
    ++m_acceptedUpdates;
}

class Fixture
{
public:
    Fixture()
        : window()
        , compositor(&window)
        , bus(QDBusConnection::systemBus())
    {
    }

    ~Fixture()
    {
        bus.unregisterService(kRenderer);
        bus.unregisterObject(QStringLiteral("/"));
    }

    bool start()
    {
        return bus.isConnected() &&
            bus.registerObject(QStringLiteral("/"), &compositor) &&
            bus.registerService(kRenderer);
    }

    QQuickWindow window;
    LipstickCompositor compositor;
    QDBusConnection bus;
};

QDBusConnection client(const QString &name)
{
    return QDBusConnection::connectToBus(
        QDBusConnection::SystemBus, name);
}

bool registerPowerd(QDBusConnection &connection)
{
    return connection.registerService(kPowerd);
}

#define REQUIRE(condition, code, detail) \
    do { \
        if (!(condition)) { \
            qCritical("%s", detail); \
            return (code); \
        } \
    } while (false)

int authorizationScenario()
{
    Fixture fixture;
    REQUIRE(fixture.start(), 10, "failed to export compositor fixture");

    QDBusConnection owner = client(QStringLiteral("power-test-owner"));
    QDBusConnection sameProcess =
        client(QStringLiteral("power-test-same-process"));
    QDBusConnection competitor =
        client(QStringLiteral("power-test-competitor"));
    REQUIRE(owner.isConnected() && sameProcess.isConnected() &&
        competitor.isConnected(), 11, "failed to create fixture clients");

    REQUIRE(update(competitor, true).type() == QDBusMessage::ReplyMessage,
            12, "stock update was not preserved before a grant");
    REQUIRE(fixture.compositor.acceptedUpdates() == 1,
            13, "stock update was not applied");

    REQUIRE(!boolReply(acquire(sameProcess, false)),
            14, "unauthorized sender acquired native control");
    REQUIRE(update(competitor, false).type() == QDBusMessage::ReplyMessage &&
            fixture.compositor.acceptedUpdates() == 2,
            15, "denied grant changed stock update behavior");

    REQUIRE(registerPowerd(owner), 16, "failed to register powerd owner");
    REQUIRE(!boolReply(acquire(sameProcess, false)),
            161, "same-process non-owner acquired control before a grant");
    REQUIRE(boolReply(acquire(owner, false)),
            17, "powerd owner was denied native control");
    REQUIRE(update(owner, true).type() == QDBusMessage::ReplyMessage,
            18, "granted sender update failed");
    REQUIRE(fixture.compositor.acceptedUpdates() == 3,
            19, "granted sender update was not applied");

    REQUIRE(!boolReply(acquire(sameProcess, false)),
            20, "same-process non-owner acquired native control");
    REQUIRE(!boolReply(acquire(competitor, false)),
            21, "competing sender acquired native control");

    const QDBusMessage denied = update(competitor, false);
    REQUIRE(isAccessDenied(denied), 22,
            "competing setUpdatesEnabled did not return AccessDenied");
    REQUIRE(fixture.compositor.acceptedUpdates() == 3,
            23, "competing sender update was applied");

    const QDBusMessage sameProcessDenied = update(sameProcess, true);
    REQUIRE(isAccessDenied(sameProcessDenied), 24,
            "same-process secondary connection was accepted");
    REQUIRE(fixture.compositor.acceptedUpdates() == 3,
            25, "same-process secondary update was applied");

    fixture.compositor.setUpdatesEnabled(false);
    REQUIRE(fixture.compositor.acceptedUpdates() == 4,
            26, "internal non-D-Bus update was rejected");

    return 0;
}

int mceScenario()
{
    Fixture fixture;
    REQUIRE(fixture.start(), 30, "failed to export compositor fixture");

    QDBusConnection owner = client(QStringLiteral("power-test-owner"));
    QDBusConnection mce = client(QStringLiteral("power-test-mce"));
    QDBusConnection competitor =
        client(QStringLiteral("power-test-competitor"));
    REQUIRE(owner.isConnected() && mce.isConnected() &&
        competitor.isConnected(), 31, "failed to create fixture clients");
    REQUIRE(registerPowerd(owner), 32, "failed to register powerd owner");

    REQUIRE(mce.registerService(kMce), 33, "failed to register MCE");
    REQUIRE(!boolReply(acquire(owner, false)),
            34, "native control was granted while MCE owned its name");
    REQUIRE(update(competitor, true).type() == QDBusMessage::ReplyMessage,
            35, "pre-grant MCE denial changed stock behavior");
    REQUIRE(fixture.compositor.acceptedUpdates() == 1,
            36, "pre-grant stock update was not applied");

    REQUIRE(mce.unregisterService(kMce), 37, "failed to unregister MCE");
    waitForEvents(150);
    REQUIRE(boolReply(acquire(owner, true)),
            38, "native control was not granted after MCE disappeared");

    REQUIRE(owner.registerService(kMce), 39,
            "powerd failed to register MCE compatibility");
    waitForEvents(150);
    REQUIRE(update(owner, true).type() == QDBusMessage::ReplyMessage,
            40, "same-owner MCE compatibility revoked native control");
    REQUIRE(owner.unregisterService(kMce), 41,
            "failed to unregister MCE compatibility");
    REQUIRE(mce.registerService(kMce), 42, "failed to restore foreign MCE");
    waitForEvents(150);
    REQUIRE(isAccessDenied(update(owner, true)), 421,
            "foreign MCE appearance did not revoke native control");
    REQUIRE(!boolReply(acquire(owner, true)), 422,
            "foreign MCE conflict did not fail closed");
    REQUIRE(mce.unregisterService(kMce), 423,
            "failed to unregister foreign MCE");
    waitForEvents(150);
    REQUIRE(!boolReply(acquire(owner, true)), 43,
            "native control was granted after prior MCE conflict");
    REQUIRE(isAccessDenied(update(owner, false)), 44,
            "stock update was restored after prior MCE conflict");
    REQUIRE(fixture.compositor.acceptedUpdates() == 2,
            45, "update was applied after MCE conflict");
    return 0;
}

int mceCompatibilityScenario()
{
    Fixture fixture;
    REQUIRE(fixture.start(), 330,
            "failed to export compositor fixture");

    QDBusConnection owner = client(QStringLiteral("power-test-owner"));
    QDBusConnection competitor =
        client(QStringLiteral("power-test-competitor"));
    REQUIRE(owner.isConnected() && competitor.isConnected(), 331,
            "failed to create MCE compatibility clients");
    REQUIRE(registerPowerd(owner), 332, "failed to register powerd owner");
    REQUIRE(owner.registerService(kMce), 333,
            "failed to pre-register MCE compatibility");

    REQUIRE(boolReply(acquire(owner, true)), 334,
            "same-owner compatibility blocked initial grant");
    REQUIRE(update(owner, true).type() == QDBusMessage::ReplyMessage,
            335, "same-owner compatibility update failed");
    REQUIRE(fixture.compositor.acceptedUpdates() == 1, 336,
            "same-owner compatibility update was not applied");
    REQUIRE(isAccessDenied(update(competitor, false)), 337,
            "competitor bypassed compatibility owner grant");
    REQUIRE(!boolReply(acquire(competitor, false)), 338,
            "competitor acquired compatibility owner grant");
    return 0;
}

int ownerLossScenario()
{
    Fixture fixture;
    REQUIRE(fixture.start(), 50, "failed to export compositor fixture");

    QString connectionName;
    {
        QDBusConnection owner = client(QStringLiteral("power-test-owner"));
        REQUIRE(owner.isConnected(), 51, "failed to create owner client");
        REQUIRE(registerPowerd(owner), 52, "failed to register powerd owner");
        REQUIRE(boolReply(acquire(owner, true)),
                53, "powerd owner was denied native control");
        connectionName = owner.name();
    }
    QDBusConnection::disconnectFromBus(connectionName);
    waitForEvents(200);

    QDBusConnection replacement =
        client(QStringLiteral("power-test-replacement"));
    REQUIRE(replacement.isConnected(), 54,
            "failed to create replacement owner");
    REQUIRE(registerPowerd(replacement), 55,
            "failed to re-register powerd owner");
    REQUIRE(isAccessDenied(update(replacement, true)), 57,
            "replacement sender wrote without a fresh grant");
    REQUIRE(fixture.compositor.acceptedUpdates() == 0,
            58, "replacement update was applied");
    REQUIRE(boolReply(acquire(replacement, true)), 56,
            "verified replacement was denied a fresh grant");
    REQUIRE(update(replacement, false).type() == QDBusMessage::ReplyMessage,
            59, "freshly granted replacement could not update");
    REQUIRE(fixture.compositor.acceptedUpdates() == 1,
            591, "replacement update was not applied after reauthorization");
    return 0;
}

int liveOwnerHandoffScenario()
{
    Fixture fixture;
    REQUIRE(fixture.start(), 90, "failed to export compositor fixture");
    QDBusConnection replacement =
        client(QStringLiteral("power-test-replacement"));
    QString connectionName;
    {
        QDBusConnection owner = client(QStringLiteral("power-test-owner"));
        REQUIRE(registerPowerd(owner), 91, "failed to register owner");
        REQUIRE(boolReply(acquire(owner, false)), 92, "initial grant failed");
        connectionName = owner.name();
        REQUIRE(owner.unregisterService(kPowerd), 93, "owner release failed");
        REQUIRE(registerPowerd(replacement), 94, "replacement name failed");
        waitForEvents(150);
        REQUIRE(isAccessDenied(update(owner, true)), 95,
                "former owner retained write authority");
        REQUIRE(isAccessDenied(update(replacement, true)), 96,
                "replacement wrote before acquiring");
        REQUIRE(!boolReply(acquire(replacement, false)), 97,
                "replacement bypassed a still-live former connection");
    }
    QDBusConnection::disconnectFromBus(connectionName);
    waitForEvents(150);
    REQUIRE(boolReply(acquire(replacement, false)), 98,
            "replacement was denied after former connection exited");
    REQUIRE(isAccessDenied(update(fixture.bus, true)), 99,
            "owner loss restored legacy display authority");
    REQUIRE(update(replacement, true).type() == QDBusMessage::ReplyMessage,
            100, "replacement update failed");
    return 0;
}

int traceOffScenario()
{
    Fixture fixture;
    REQUIRE(fixture.start(), 60, "failed to export compositor fixture");

    QDBusConnection owner = client(QStringLiteral("power-test-owner"));
    QDBusConnection listener = client(QStringLiteral("power-test-listener"));
    REQUIRE(owner.isConnected() && listener.isConnected(),
            61, "failed to create trace-off clients");
    REQUIRE(registerPowerd(owner), 62, "failed to register powerd owner");

    FrameReceiver receiver;
    REQUIRE(listener.connect(
        kRenderer, QStringLiteral("/"), kPowerInterface,
        QStringLiteral("FramePresented"),
        &receiver, SLOT(onFramePresented(qlonglong))),
        63, "failed to subscribe to FramePresented");
    REQUIRE(boolReply(acquire(owner, false)),
            64, "trace-off owner was denied native control");
    REQUIRE(update(owner, true).type() == QDBusMessage::ReplyMessage,
            65, "trace-off update failed");
    REQUIRE(emitFrame(&fixture.window), 66, "failed to invoke frameSwapped");
    waitForEvents(150);
    REQUIRE(receiver.count == 0 && receiver.timestamp == 0,
            67, "trace-off emitted or captured FramePresented");
    return 0;
}

int traceOnScenario()
{
    Fixture fixture;
    REQUIRE(fixture.start(), 70, "failed to export compositor fixture");

    QDBusConnection owner = client(QStringLiteral("power-test-owner"));
    QDBusConnection listener = client(QStringLiteral("power-test-listener"));
    REQUIRE(owner.isConnected() && listener.isConnected(),
            71, "failed to create trace-on clients");
    REQUIRE(registerPowerd(owner), 72, "failed to register powerd owner");

    FrameReceiver receiver;
    REQUIRE(listener.connect(
        kRenderer, QStringLiteral("/"), kPowerInterface,
        QStringLiteral("FramePresented"),
        &receiver, SLOT(onFramePresented(qlonglong))),
        73, "failed to subscribe to FramePresented");
    REQUIRE(boolReply(acquire(owner, true)),
            74, "trace-on owner was denied native control");

    const qlonglong firstStart = monotonicNanoseconds();
    REQUIRE(update(owner, true).type() == QDBusMessage::ReplyMessage,
            75, "first trace-on update failed");
    REQUIRE(emitFrame(&fixture.window), 76, "failed to invoke first frame");
    waitForEvents(150);
    const qlonglong firstEnd = monotonicNanoseconds();
    REQUIRE(receiver.count == 1, 77,
            "first native update did not emit one FramePresented");
    REQUIRE(receiver.timestamp >= firstStart &&
        receiver.timestamp <= firstEnd, 78,
        "FramePresented timestamp is not CLOCK_MONOTONIC");

    const qlonglong firstTimestamp = receiver.timestamp;
    REQUIRE(emitFrame(&fixture.window), 79, "failed to invoke extra frame");
    waitForEvents(100);
    REQUIRE(receiver.count == 1, 80,
            "FramePresented repeated without a native update");

    REQUIRE(update(owner, true).type() == QDBusMessage::ReplyMessage,
            81, "second trace-on update failed");
    REQUIRE(emitFrame(&fixture.window), 82, "failed to invoke second wake frame");
    waitForEvents(150);
    REQUIRE(receiver.count == 2, 83,
            "second native update did not emit one FramePresented");
    REQUIRE(receiver.timestamp >= firstTimestamp, 84,
            "second FramePresented timestamp moved backwards");

    REQUIRE(update(owner, false).type() == QDBusMessage::ReplyMessage,
            85, "trace-on disable update failed");
    REQUIRE(emitFrame(&fixture.window), 86, "failed to invoke disable frame");
    waitForEvents(100);
    REQUIRE(receiver.count == 2, 87,
            "native disable update emitted FramePresented");
    return 0;
}

int main(int argc, char **argv)
{
    const QByteArray sessionAddress = qgetenv("DBUS_SESSION_BUS_ADDRESS");
    if (sessionAddress.isEmpty()) {
        qCritical("Run this test under dbus-run-session");
        return 1;
    }
    qputenv("QT_QPA_PLATFORM", QByteArrayLiteral("offscreen"));
    qputenv("DBUS_SYSTEM_BUS_ADDRESS", sessionAddress);

    QGuiApplication application(argc, argv);
    const QString scenario = application.arguments().value(1);
    int result = 0;
    if (scenario == QLatin1String("authorization"))
        result = authorizationScenario();
    else if (scenario == QLatin1String("mce"))
        result = mceScenario();
    else if (scenario == QLatin1String("mce-compat"))
        result = mceCompatibilityScenario();
    else if (scenario == QLatin1String("owner-loss"))
        result = ownerLossScenario();
    else if (scenario == QLatin1String("live-owner-handoff"))
        result = liveOwnerHandoffScenario();
    else if (scenario == QLatin1String("trace-off"))
        result = traceOffScenario();
    else if (scenario == QLatin1String("trace-on"))
        result = traceOnScenario();
    else {
        qCritical("Unknown scenario: %s", qPrintable(scenario));
        result = 2;
    }
    if (result == 0)
        qInfo().noquote() << "PASS" << scenario;
    return result;
}

#include "tst_compositor_power.moc"
