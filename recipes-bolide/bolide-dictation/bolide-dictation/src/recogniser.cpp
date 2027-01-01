#include "recogniser.h"

#include <transcribe.h>

#include <QDebug>

namespace {

void onLog(transcribe_log_level level, const char *message, void *)
{
    if (level == TRANSCRIBE_LOG_LEVEL_ERROR)
        qWarning() << "engine:" << QString::fromUtf8(message).trimmed();
}

} // namespace

Recogniser::Recogniser(const QString &model, QObject *parent)
    : QObject(parent), m_model(model)
{
}

Recogniser::~Recogniser()
{
    if (!m_thread.joinable())
        return;
    {
        std::lock_guard<std::mutex> lock(m_mutex);
        m_stop = true;
        m_wanted = 0;
    }
    m_wake.notify_one();
    m_thread.join();
}

void Recogniser::prepare()
{
    if (!m_thread.joinable())
        m_thread = std::thread(&Recogniser::work, this);
}

int Recogniser::transcribe(std::vector<float> samples)
{
    prepare();
    {
        std::lock_guard<std::mutex> lock(m_mutex);
        m_samples = std::move(samples);
        m_waiting = true;
        m_wanted = ++m_lastJob;
    }
    m_wake.notify_one();
    return m_lastJob;
}

void Recogniser::cancel()
{
    std::lock_guard<std::mutex> lock(m_mutex);
    m_waiting = false;
    m_wanted = 0;
}

bool Recogniser::superseded(void *self)
{
    const auto *me = static_cast<Recogniser *>(self);
    return me->m_wanted != me->m_running;
}

void Recogniser::work()
{
    transcribe_log_set(onLog, nullptr);
    transcribe_init_backends_default();
    transcribe_session_params params;
    transcribe_session_params_init(&params);
    params.n_threads = 4;
    transcribe_session *session = nullptr;
    const transcribe_status opened = transcribe_open(
        m_model.toUtf8().constData(), nullptr, &params, &session);
    if (opened != TRANSCRIBE_OK)
        qWarning() << "cannot read the speech model:" << transcribe_status_string(opened);
    else
        transcribe_set_abort_callback(session, &Recogniser::superseded, this);

    std::unique_lock<std::mutex> lock(m_mutex);
    for (;;) {
        m_wake.wait(lock, [this] { return m_waiting || m_stop; });
        if (m_stop)
            break;
        const std::vector<float> samples = std::move(m_samples);
        m_waiting = false;
        m_running = m_wanted;
        const int job = m_running;
        lock.unlock();

        const transcribe_status status = session
            ? transcribe_run(session, samples.data(), static_cast<int>(samples.size()), nullptr)
            : opened;
        if (status == TRANSCRIBE_OK)
            emit transcribed(job, QString::fromUtf8(transcribe_full_text(session)).simplified());
        else if (status != TRANSCRIBE_ERR_ABORTED)
            emit failed(job);

        lock.lock();
    }
    lock.unlock();
    transcribe_close(session);
}
