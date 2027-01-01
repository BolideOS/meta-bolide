#include "dictation.h"

#include <QCommandLineParser>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDebug>

#include <cstdlib>

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);

    QCommandLineParser options;
    options.addHelpOption();
    const QCommandLineOption model(QStringLiteral("model"), QStringLiteral("Speech model."),
                                   QStringLiteral("file"), QStringLiteral(DICTATION_MODEL));
    const QCommandLineOption source(QStringLiteral("source"), QStringLiteral("PulseAudio source."),
                                    QStringLiteral("name"), QStringLiteral(DICTATION_SOURCE));
    const QCommandLineOption input(QStringLiteral("input"),
                                   QStringLiteral("Hear this 16 kHz mono WAV file instead of the microphone."),
                                   QStringLiteral("file"));
    options.addOptions({model, source, input});
    options.process(app);

    Dictation dictation(options.value(model), options.value(source), options.value(input));
    QObject::connect(&dictation, &Dictation::quitRequested, &app, &QCoreApplication::quit);

    QDBusConnection bus = QDBusConnection::sessionBus();
    const QString name = QString::fromLatin1(Dictation::serviceName());
    if (!bus.registerObject(QString::fromLatin1(Dictation::objectPath()), &dictation,
                            QDBusConnection::ExportScriptableSlots
                                | QDBusConnection::ExportScriptableSignals)
        || !bus.registerService(name)) {
        qCritical() << "cannot own" << name;
        return 1;
    }

    app.exec();
    // Send what is still waiting, then leave without tidying up: the recorder or
    // the model may be in the middle of something, and the audio lease ends with
    // the connection.
    bus.unregisterService(name);
    QCoreApplication::processEvents(QEventLoop::AllEvents, 100);
    std::_Exit(0);
}
