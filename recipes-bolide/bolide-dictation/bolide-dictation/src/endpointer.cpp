#include "endpointer.h"

#include <algorithm>
#include <cmath>

namespace {

const double kQuietest = 1.5;       // below this the microphone only has rounding noise
const double kSpeechOverRoom = 2.8; // about 9 dB
const double kSpeechFloor = 7.0;
const double kPauseOverRoom = 1.9;
const double kPauseUnderPeak = 0.07; // about -23 dB
const int kLoudFrames = 4;           // 80 ms of voice, longer than a tap or a click
const int kLeadFrames = 15;          // soft first sounds ("s", "f") come before the loud part
const int kTailFrames = 18;
const size_t kFloorBlocks = 15;      // 3 s

} // namespace

// The level of the frame without rumble. The sound hardware adds a 47 Hz hum,
// louder than most voices, for a second and a half after it wakes up: hence a
// steep high-pass (120 Hz, fourth-order Butterworth in two sections).
double Endpointer::loudness(const int16_t *frame)
{
    static const double damping[2] = {0.9238795, 0.3826834};
    const double w = 2.0 * M_PI * 120.0 / kRate;
    double sum = 0;
    for (int i = 0; i < kFrame; ++i) {
        double x = frame[i];
        for (int s = 0; s < 2; ++s) {
            const double alpha = std::sin(w) * damping[s];
            const double a0 = 1.0 + alpha, b = (1.0 + std::cos(w)) / 2.0;
            double *z = m_filter[s];
            const double y = (b * x + z[0]) / a0;
            z[0] = -2.0 * b * x + 2.0 * std::cos(w) * y + z[1];
            z[1] = b * x - (1.0 - alpha) * y;
            x = y;
        }
        sum += x * x;
    }
    return std::sqrt(sum / kFrame);
}

double Endpointer::roomNoise() const
{
    double floor = m_blockFrames ? m_blockMin : 1e9;
    for (double v : m_recent)
        floor = std::min(floor, v);
    return std::max(floor, kQuietest);
}

Endpointer::Event Endpointer::feed(const int16_t *frame)
{
    const double rms = loudness(frame);
    m_smooth = m_frames ? 0.6 * m_smooth + 0.4 * rms : rms;
    ++m_frames;

    m_blockMin = m_blockFrames ? std::min(m_blockMin, m_smooth) : m_smooth;
    if (++m_blockFrames == 10) {
        m_recent.push_back(m_blockMin);
        if (m_recent.size() > kFloorBlocks)
            m_recent.pop_front();
        m_blockFrames = 0;
    }

    const double room = roomNoise();
    const int ms = m_frames * kFrameMs;

    if (!m_speaking) {
        const bool loud = rms > std::max(room * kSpeechOverRoom, kSpeechFloor);
        m_loudRun = loud ? m_loudRun + 1 : 0;
        if (m_loudRun >= kLoudFrames) {
            m_speaking = true;
            m_first = m_frames - m_loudRun;
            m_last = m_frames;
            m_peak = m_smooth;
            return Event::Started;
        }
        return ms >= m_times.silenceMs ? Event::Silence : Event::None;
    }

    // The peak fades slowly (half in 4 s) so one loud word does not turn the
    // rest of the phrase into a pause.
    m_peak = std::max(m_peak * 0.9965, m_smooth);
    const double pause = std::max({room * kPauseOverRoom, m_peak * kPauseUnderPeak,
                                   kSpeechFloor * 0.6});
    if (m_smooth < pause) {
        ++m_quietRun;
    } else {
        m_quietRun = 0;
        m_last = m_frames;
    }

    if (ms >= m_times.fullMs)
        return Event::Full;
    const int quietMs = m_quietRun * kFrameMs;
    if (m_paused && m_quietRun == 0) {
        m_paused = false;
        return Event::Resumed;
    }
    if (quietMs >= m_times.endMs)
        return Event::Ended;
    if (!m_paused && quietMs >= m_times.pauseMs) {
        m_paused = true;
        return Event::Paused;
    }
    return Event::None;
}

int Endpointer::level() const
{
    const double over = m_smooth / std::max(roomNoise(), 3.0);
    const double db = 20.0 * std::log10(std::max(over, 1.0));
    return static_cast<int>(std::min(100.0, db * 100.0 / 36.0));
}

size_t Endpointer::begin() const
{
    return static_cast<size_t>(std::max(0, m_first - kLeadFrames)) * kFrame;
}

size_t Endpointer::end() const
{
    return static_cast<size_t>(std::min(m_frames, m_last + kTailFrames)) * kFrame;
}
