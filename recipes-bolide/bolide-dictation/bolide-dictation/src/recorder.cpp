#include "recorder.h"

#include <pulse/error.h>
#include <pulse/simple.h>

#include <QDebug>
#include <QFile>

#include <chrono>

namespace {

const int kRate = 16000;
const int kPiece = kRate / 10 * 2; // 100 ms of 16-bit samples
const int kRetryMs = 100;
const int kGiveUpMs = 12000;
const int kWavHeader = 44;

} // namespace

Recorder::Recorder(const QString &source, const QString &wav, QObject *parent)
    : QObject(parent), m_source(source), m_wav(wav)
{
}

Recorder::~Recorder()
{
    stop();
    if (m_thread.joinable())
        m_thread.join();
}

void Recorder::start()
{
    stop();
    if (m_thread.joinable())
        m_thread.join();
    m_stop = std::make_shared<std::atomic<bool>>(false);
    m_thread = std::thread(m_wav.isEmpty() ? &Recorder::record : &Recorder::play,
                           this, m_stop, m_run);
}

void Recorder::stop()
{
    ++m_run;
    if (m_stop)
        *m_stop = true;
}

void Recorder::send(int run, const QByteArray &samples)
{
    QMetaObject::invokeMethod(this, [this, run, samples] {
        if (run != m_run)
            return;
        if (samples.isEmpty())
            emit failed();
        else
            emit heard(samples);
    }, Qt::QueuedConnection);
}

void Recorder::record(Flag stop, int run)
{
    const pa_sample_spec spec = {PA_SAMPLE_S16LE, kRate, 1};
    pa_buffer_attr buffer;
    buffer.maxlength = buffer.tlength = buffer.prebuf = buffer.minreq = uint32_t(-1);
    buffer.fragsize = kPiece;

    const QByteArray source = m_source.toUtf8();
    pa_simple *stream = nullptr;
    int error = 0;
    for (int waited = 0; !stream && !*stop && waited < kGiveUpMs; waited += kRetryMs) {
        stream = pa_simple_new(nullptr, "Dictation", PA_STREAM_RECORD,
                               source.isEmpty() ? nullptr : source.constData(),
                               "Dictation", &spec, nullptr, &buffer, &error);
        if (!stream)
            std::this_thread::sleep_for(std::chrono::milliseconds(kRetryMs));
    }
    if (!stream) {
        if (!*stop)
            qWarning() << "no microphone:" << pa_strerror(error);
        send(run, QByteArray());
        return;
    }

    while (!*stop) {
        QByteArray piece(kPiece, Qt::Uninitialized);
        if (pa_simple_read(stream, piece.data(), size_t(piece.size()), &error) < 0) {
            qWarning() << "the microphone stopped:" << pa_strerror(error);
            send(run, QByteArray());
            break;
        }
        send(run, piece);
    }
    pa_simple_free(stream);
}

void Recorder::play(Flag stop, int run)
{
    QFile file(m_wav);
    if (!file.open(QIODevice::ReadOnly) || !file.seek(kWavHeader)) {
        send(run, QByteArray());
        return;
    }
    while (!*stop) {
        QByteArray piece = file.read(kPiece);
        piece.append(QByteArray(kPiece - piece.size(), '\0'));
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
        send(run, piece);
    }
}
