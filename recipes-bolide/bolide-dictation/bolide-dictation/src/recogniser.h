#ifndef RECOGNISER_H
#define RECOGNISER_H

#include <QObject>
#include <QString>

#include <atomic>
#include <condition_variable>
#include <mutex>
#include <thread>
#include <vector>

// The speech model on its own thread. One phrase at a time: a new one, or
// cancel(), stops the one being worked on within a few milliseconds.
class Recogniser : public QObject
{
    Q_OBJECT

public:
    explicit Recogniser(const QString &model, QObject *parent = nullptr);
    ~Recogniser() override;

    // Reads the model ahead of the first phrase.
    void prepare();
    // 16 kHz mono. Returns the number the answer will carry.
    int transcribe(std::vector<float> samples);
    void cancel();

signals:
    void transcribed(int job, const QString &text);
    void failed(int job);

private:
    void work();
    static bool superseded(void *self);

    const QString m_model;
    std::thread m_thread;
    std::mutex m_mutex;
    std::condition_variable m_wake;
    std::vector<float> m_samples; // guarded by m_mutex
    bool m_waiting = false;       // guarded by m_mutex
    bool m_stop = false;          // guarded by m_mutex
    std::atomic<int> m_wanted{0};
    int m_running = 0; // worker thread only
    int m_lastJob = 0;
};

#endif
