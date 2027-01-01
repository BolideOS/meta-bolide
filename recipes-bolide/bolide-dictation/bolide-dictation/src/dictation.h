#ifndef DICTATION_H
#define DICTATION_H

#include "endpointer.h"
#include "recogniser.h"
#include "recorder.h"

#include <QDBusContext>
#include <QDBusServiceWatcher>
#include <QObject>
#include <QString>
#include <QTimer>

#include <vector>

// org.bolideos.Dictation on the session bus: listens to one spoken phrase and
// answers with its text. Everything happens on the watch: the sound is never
// stored or sent anywhere, and the signals go only to the program that asked.
//
// Start() leads to State "starting" (the sound hardware wakes up, about three
// seconds), "listening" and "working", then to one Result or Failed, and "idle".
// Nothing runs between phrases: the service leaves a few seconds after the last.
class Dictation : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bolideos.Dictation")

public:
    static const char *serviceName() { return "org.bolideos.Dictation"; }
    static const char *objectPath() { return "/org/bolideos/Dictation"; }

    Dictation(const QString &model, const QString &source, const QString &wav,
              QObject *parent = nullptr);

public slots:
    Q_SCRIPTABLE bool Start();
    // Enough said: write down what was heard so far.
    Q_SCRIPTABLE void Finish();
    Q_SCRIPTABLE void Cancel();

signals:
    Q_SCRIPTABLE void State(const QString &state);
    Q_SCRIPTABLE void Level(int percent);
    Q_SCRIPTABLE void Result(const QString &text);
    // "nothing-heard", "no-audio" or "no-model".
    Q_SCRIPTABLE void Failed(const QString &reason);

    void quitRequested();

private slots:
    void onDisplayState(const QString &state);

private:
    enum class Phase { Idle, Starting, Listening, Working };

    void onHeard(const QByteArray &samples);
    void onNoSound();
    void listen();
    void onTranscribed(int job, const QString &text);
    void setPhase(Phase phase);
    void transcribe();
    void phraseOver();
    void answer(const QString &text);
    void fail(const QString &reason);
    void rest(int lingerMs);
    void tell(const char *signal, const QVariant &value);

    void wakeWatch();
    void leaseAudio();
    void boost();
    void pauseMusic();
    void resumeMusic();

    const QString m_modelFile;
    const bool m_realMicrophone;
    Recorder m_recorder;
    Recogniser m_recogniser;
    Endpointer m_phrase;
    std::vector<int16_t> m_samples; // everything since the last noise
    size_t m_fed = 0;               // of which the detector has seen this much
    int m_noises = 0;
    bool m_finished = false;        // the caller said so
    Phase m_phase = Phase::Idle;
    QString m_caller;
    QDBusServiceWatcher m_callerWatch;
    QTimer m_noSound, m_boost, m_quit;
    QString m_leaseId;
    int m_session = 0;
    int m_job = 0;
    bool m_answered = false;
    QString m_text;
    bool m_musicPaused = false;
};

#endif
