#ifndef RECORDER_H
#define RECORDER_H

#include <QByteArray>
#include <QObject>
#include <QString>

#include <atomic>
#include <memory>
#include <thread>

// Reads 16 kHz mono 16-bit sound in 100 ms pieces on its own thread, and keeps
// trying for a while: on the watch PulseAudio only starts when it is needed.
class Recorder : public QObject
{
    Q_OBJECT

public:
    // wav: play this file instead of the microphone, in real time (tests).
    Recorder(const QString &source, const QString &wav, QObject *parent = nullptr);
    ~Recorder() override;

    void start();
    void stop();

signals:
    void heard(const QByteArray &samples);
    void failed();

private:
    using Flag = std::shared_ptr<std::atomic<bool>>;
    void record(Flag stop, int run);
    void play(Flag stop, int run);
    // Hands a piece to the main thread; an empty one means the sound is gone.
    void send(int run, const QByteArray &samples);

    const QString m_source;
    const QString m_wav;
    std::thread m_thread;
    Flag m_stop;
    int m_run = 0; // main thread only: drops what an older recording still sends
};

#endif
