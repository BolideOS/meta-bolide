#ifndef ENDPOINTER_H
#define ENDPOINTER_H

#include <cstddef>
#include <cstdint>
#include <deque>

// Finds where a spoken phrase begins and ends in a 16 kHz mono stream.
//
// The watch microphone is quiet (speech is only tens to hundreds of 16-bit
// steps), so loudness is judged against the room: the noise floor is learned
// from the quietest recent moments, and the phrase's own loudest part decides
// how quiet counts as a pause.
class Endpointer
{
public:
    static const int kRate = 16000;
    static const int kFrameMs = 20;
    static const int kFrame = kRate * kFrameMs / 1000;

    enum class Event {
        None,
        Started,  // someone began to speak
        Paused,   // a short pause: probably the end
        Resumed,  // no, they went on
        Ended,    // a long pause: the phrase is over
        Silence,  // nobody said anything
        Full      // the longest phrase there is room for
    };

    struct Times {
        int pauseMs = 360;
        int endMs = 1000;
        int silenceMs = 7000;
        int fullMs = 20000;
    };

    Endpointer() = default;
    explicit Endpointer(const Times &times) : m_times(times) {}

    // Takes kFrame samples.
    Event feed(const int16_t *frame);

    bool speaking() const { return m_speaking; }
    // 0 (the room) to 100 (speaking up), for the picture on the screen.
    int level() const;
    // The phrase so far with a little air around it, in samples from the start.
    size_t begin() const;
    size_t end() const;

private:
    double loudness(const int16_t *frame);
    double roomNoise() const;

    Times m_times;
    double m_filter[2][2] = {};
    std::deque<double> m_recent; // one minimum per 200 ms, for the noise floor
    double m_blockMin = 0;
    int m_blockFrames = 0;
    double m_smooth = 0, m_peak = 0;
    int m_frames = 0;
    int m_loudRun = 0, m_quietRun = 0;
    int m_first = 0, m_last = 0;
    bool m_speaking = false, m_paused = false;
};

#endif
