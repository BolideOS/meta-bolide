#include "dictation.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>

#include <algorithm>
#include <cmath>
#include <functional>

namespace {

const int kLeaseMs = 60000;
const int kFirstSoundMs = 14000; // longer than the recorder itself keeps trying
const int kNextSoundMs = 3000;
const int kBoostMs = 4000;
const int kBoostEveryMs = 3500;
const int kLingerMs = 8000;      // the next phrase then starts without the wait
const int kLingerCancelledMs = 3000;
const int kShortest = 16000 * 3 / 10;
const int kMostNoises = 3;

QDBusMessage powerd(const char *method, const QVariantList &args = {})
{
    QDBusMessage call = QDBusMessage::createMethodCall(
        QStringLiteral("org.bolideos.powerd"), QStringLiteral("/org/bolideos/powerd"),
        QStringLiteral("org.bolideos.powerd.ProfileManager"), QLatin1String(method));
    call.setArguments(args);
    call.setAutoStartService(false);
    return call;
}

QDBusMessage display(const char *method)
{
    QDBusMessage call = QDBusMessage::createMethodCall(
        QStringLiteral("com.nokia.mce"), QStringLiteral("/com/nokia/mce/request"),
        QStringLiteral("com.nokia.mce.request"), QLatin1String(method));
    call.setAutoStartService(false);
    return call;
}

QDBusMessage music(const char *method)
{
    QDBusMessage call = QDBusMessage::createMethodCall(
        QStringLiteral("org.bolideos.Music"), QStringLiteral("/org/bolideos/Music"),
        QStringLiteral("org.bolideos.Music"), QLatin1String(method));
    call.setAutoStartService(false);
    return call;
}

// Both powerd and the music player answer with a JSON object.
void whenAnswered(const QDBusPendingCall &call, QObject *parent,
                  const std::function<void(const QJsonObject &)> &done)
{
    auto *watcher = new QDBusPendingCallWatcher(call, parent);
    QObject::connect(watcher, &QDBusPendingCallWatcher::finished, parent,
                     [watcher, done] {
        const QDBusPendingReply<QString> reply = *watcher;
        watcher->deleteLater();
        done(reply.isError() ? QJsonObject()
                             : QJsonDocument::fromJson(reply.value().toUtf8()).object());
    });
}

} // namespace

Dictation::Dictation(const QString &model, const QString &source, const QString &wav,
                     QObject *parent)
    : QObject(parent), m_modelFile(model), m_realMicrophone(wav.isEmpty()),
      m_recorder(source, wav), m_recogniser(model)
{
    connect(&m_recorder, &Recorder::heard, this, &Dictation::onHeard);
    connect(&m_recorder, &Recorder::failed, this, &Dictation::onNoSound);
    connect(&m_recogniser, &Recogniser::transcribed, this, &Dictation::onTranscribed);
    connect(&m_recogniser, &Recogniser::failed, this, [this](int job) {
        if (job == m_job)
            fail(QStringLiteral("no-model"));
    });

    m_noSound.setSingleShot(true);
    connect(&m_noSound, &QTimer::timeout, this, &Dictation::onNoSound);
    m_boost.setInterval(kBoostEveryMs);
    connect(&m_boost, &QTimer::timeout, this, &Dictation::boost);
    m_quit.setSingleShot(true);
    connect(&m_quit, &QTimer::timeout, this, &Dictation::quitRequested);
    m_quit.start(kLingerMs);

    m_callerWatch.setConnection(QDBusConnection::sessionBus());
    m_callerWatch.setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(&m_callerWatch, &QDBusServiceWatcher::serviceUnregistered, this,
            &Dictation::Cancel);
    QDBusConnection::systemBus().connect(
        QString(), QStringLiteral("/com/nokia/mce/signal"),
        QStringLiteral("com.nokia.mce.signal"), QStringLiteral("display_status_ind"),
        this, SLOT(onDisplayState(QString)));
}

bool Dictation::Start()
{
    if (m_phase != Phase::Idle)
        rest(kLingerMs);
    ++m_session;
    m_caller = calledFromDBus() ? message().service() : QString();
    m_callerWatch.setWatchedServices(m_caller.isEmpty() ? QStringList()
                                                        : QStringList(m_caller));
    if (!QFile::exists(m_modelFile)) {
        fail(QStringLiteral("no-model"));
        return false;
    }

    m_quit.stop();
    m_samples.clear();
    m_fed = 0;
    m_phrase = Endpointer();
    m_noises = 0;
    m_finished = false;
    m_job = 0;
    m_answered = false;
    setPhase(Phase::Starting);

    wakeWatch();
    m_recogniser.prepare();
    m_recorder.start();
    m_noSound.start(kFirstSoundMs);
    return true;
}

void Dictation::Finish()
{
    if (m_phase != Phase::Listening)
        return;
    m_finished = true;
    if (!m_phrase.speaking() && m_samples.size() < size_t(kShortest))
        fail(QStringLiteral("nothing-heard"));
    else
        phraseOver();
}

void Dictation::Cancel()
{
    if (m_phase == Phase::Idle)
        m_quit.start(0);
    else
        rest(kLingerCancelledMs);
}

void Dictation::onDisplayState(const QString &state)
{
    if (state == QLatin1String("off") && m_phase != Phase::Idle) {
        tell("Failed", QStringLiteral("interrupted"));
        rest(0);
    }
}

void Dictation::onHeard(const QByteArray &samples)
{
    if (m_phase == Phase::Starting) {
        setPhase(Phase::Listening);
        QDBusConnection::systemBus().send(display("req_display_blanking_pause"));
    }
    if (m_phase == Phase::Idle)
        return;
    m_noSound.start(kNextSoundMs);

    const auto *data = reinterpret_cast<const int16_t *>(samples.constData());
    m_samples.insert(m_samples.end(), data, data + samples.size() / int(sizeof(int16_t)));
    if (m_phase == Phase::Listening)
        listen();
    if (m_phase == Phase::Listening)
        tell("Level", m_phrase.level());
}

void Dictation::onNoSound()
{
    // The phrase being written down does not need the microphone any more.
    if (m_phase != Phase::Working)
        fail(QStringLiteral("no-audio"));
}

void Dictation::listen()
{
    while (m_fed + Endpointer::kFrame <= m_samples.size()) {
        const int16_t *frame = &m_samples[m_fed];
        m_fed += Endpointer::kFrame;
        switch (m_phrase.feed(frame)) {
        case Endpointer::Event::Paused:
            // Most pauses are the end: writing already starts while still
            // listening, which hides most of the wait.
            transcribe();
            break;
        case Endpointer::Event::Resumed:
            m_recogniser.cancel();
            m_job = 0;
            m_answered = false;
            break;
        case Endpointer::Event::Ended:
        case Endpointer::Event::Full:
            phraseOver();
            return;
        case Endpointer::Event::Silence:
            fail(QStringLiteral("nothing-heard"));
            return;
        case Endpointer::Event::Started:
        case Endpointer::Event::None:
            break;
        }
    }
}

void Dictation::transcribe()
{
    const size_t from = m_phrase.speaking() ? m_phrase.begin() : 0;
    const size_t to = m_phrase.speaking() ? std::min(m_phrase.end(), m_fed) : m_fed;
    int peak = 1;
    for (size_t i = from; i < to; ++i)
        peak = std::max(peak, std::abs(int(m_samples[i])));
    // The microphone is quiet: bring the phrase up to a normal level.
    const float gain = std::min(0.7f / float(peak), 40.0f / 32768.0f);
    std::vector<float> phrase(to - from);
    for (size_t i = from; i < to; ++i)
        phrase[i - from] = float(m_samples[i]) * gain;

    m_answered = false;
    m_job = m_recogniser.transcribe(std::move(phrase));
    boost();
}

// The microphone stays on while the phrase is written down, in case it turns
// out to have been only a noise.
void Dictation::phraseOver()
{
    if (m_answered) {
        answer(m_text);
        return;
    }
    setPhase(Phase::Working);
    if (!m_job)
        transcribe();
}

void Dictation::onTranscribed(int job, const QString &text)
{
    if (job != m_job)
        return;
    // A buzz or a cough may be taken for one of these, which nobody writes alone.
    static const QRegularExpression noWord(
        QStringLiteral("^(?:(?:h*m+|u+h*m+|[aou]+h+)\\W*)+$"),
        QRegularExpression::CaseInsensitiveOption);
    m_answered = true;
    m_text = noWord.match(text).hasMatch() ? QString() : text;
    if (m_phase == Phase::Working)
        answer(m_text);
}

void Dictation::answer(const QString &text)
{
    if (!text.isEmpty()) {
        tell("Result", text);
        rest(kLingerMs);
    } else if (m_finished || ++m_noises > kMostNoises) {
        fail(QStringLiteral("nothing-heard"));
    } else {
        // A cough or a door. Someone may have begun to speak meanwhile.
        m_samples.erase(m_samples.begin(), m_samples.begin() + long(m_fed));
        m_fed = 0;
        m_phrase = Endpointer();
        m_job = 0;
        m_answered = false;
        setPhase(Phase::Listening);
        m_noSound.start(kNextSoundMs);
        listen();
    }
}

void Dictation::fail(const QString &reason)
{
    tell("Failed", reason);
    // Without sound the recorder may hang in PulseAudio: begin afresh next time.
    rest(reason == QLatin1String("no-audio") ? 0 : kLingerMs);
}

void Dictation::rest(int lingerMs)
{
    m_recorder.stop();
    m_recogniser.cancel();
    m_job = 0;
    m_noSound.stop();
    resumeMusic();
    m_samples.clear();
    m_text.clear();
    if (m_phase != Phase::Idle)
        QDBusConnection::systemBus().send(display("req_display_cancel_blanking_pause"));
    setPhase(Phase::Idle);
    m_callerWatch.setWatchedServices({});
    m_quit.start(lingerMs);
}

void Dictation::setPhase(Phase phase)
{
    if (phase == m_phase)
        return;
    m_phase = phase;
    if (phase == Phase::Idle)
        m_boost.stop();
    static const char *const names[] = {"idle", "starting", "listening", "working"};
    tell("State", QString::fromLatin1(names[int(phase)]));
}

void Dictation::tell(const char *signal, const QVariant &value)
{
    if (m_caller.isEmpty())
        return;
    QDBusMessage message = QDBusMessage::createTargetedSignal(
        m_caller, QString::fromLatin1(objectPath()),
        QString::fromLatin1(serviceName()), QString::fromLatin1(signal));
    message.setArguments({value});
    QDBusConnection::sessionBus().send(message);
}

void Dictation::wakeWatch()
{
    boost();
    m_boost.start();
    QDBusConnection::systemBus().send(display("req_display_blanking_pause"));
    if (m_realMicrophone) {
        leaseAudio();
        pauseMusic();
    }
}

// Sound is off on the watch until someone asks for it. The lease ends by
// itself when this service leaves the bus.
void Dictation::leaseAudio()
{
    const int session = m_session;
    const bool renew = !m_leaseId.isEmpty();
    const QDBusMessage call = renew
        ? powerd("RenewAudioLease", {m_leaseId, kLeaseMs})
        : powerd("AcquireAudioLease", {QStringLiteral("dictation"), kLeaseMs});
    whenAnswered(QDBusConnection::systemBus().asyncCall(call, 5000), this,
                 [this, session, renew](const QJsonObject &reply) {
        const bool ok = reply.value(QStringLiteral("ok")).toBool();
        if (ok) {
            if (!renew)
                m_leaseId = reply.value(QStringLiteral("leaseId")).toString();
            return;
        }
        m_leaseId.clear();
        if (session != m_session || m_phase == Phase::Idle)
            return;
        if (renew)
            leaseAudio();
        else
            fail(QStringLiteral("no-audio"));
    });
}

void Dictation::boost()
{
    if (m_phase == Phase::Listening && (!m_job || m_answered))
        return;
    QDBusConnection::systemBus().send(powerd("RequestInteractionBoost", {kBoostMs}));
}

void Dictation::pauseMusic()
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.interface()->isServiceRegistered(QStringLiteral("org.bolideos.Music")))
        return;
    const int session = m_session;
    whenAnswered(bus.asyncCall(music("Snapshot"), 2000), this,
                 [this, session](const QJsonObject &state) {
        if (session != m_session || m_phase == Phase::Idle || m_musicPaused
            || !state.value(QStringLiteral("wantPlay")).toBool())
            return;
        m_musicPaused = true;
        QDBusConnection::sessionBus().send(music("Toggle"));
    });
}

void Dictation::resumeMusic()
{
    if (!m_musicPaused)
        return;
    m_musicPaused = false;
    QDBusConnection::sessionBus().send(music("Toggle"));
}
