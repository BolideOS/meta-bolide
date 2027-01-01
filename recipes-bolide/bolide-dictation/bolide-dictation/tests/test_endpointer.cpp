// The phrase detector on made-up sound: a quiet room and "speech" (a tone in
// syllables with short gaps) at the low level of the watch's microphone.
#include "endpointer.h"

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <vector>

namespace {

using Event = Endpointer::Event;
int failures = 0;

void check(bool ok, const char *what)
{
    std::printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    failures += ok ? 0 : 1;
}

class Sound
{
public:
    Sound &room(int ms, double noise = 1) { return add(ms, 0, noise); }
    Sound &speech(int ms, double level = 120, double noise = 1) { return add(ms, level, noise); }
    // What the sound hardware adds while it wakes up.
    Sound &hum(int ms)
    {
        for (int i = 0; i < ms * 16 && i < int(m_samples.size()); ++i)
            m_samples[i] += int16_t(std::lround(170 * std::sin(2 * M_PI * 46.9 * i / Endpointer::kRate)));
        return *this;
    }

    // Everything the detector says, with the time in ms it said it.
    std::vector<std::pair<Event, int>> hear(Endpointer &detector) const
    {
        std::vector<std::pair<Event, int>> events;
        for (size_t i = 0; i + Endpointer::kFrame <= m_samples.size(); i += Endpointer::kFrame) {
            const Event event = detector.feed(&m_samples[i]);
            if (event != Event::None)
                events.emplace_back(event, int((i + Endpointer::kFrame) / 16));
            if (event >= Event::Ended)
                break;
        }
        return events;
    }

private:
    Sound &add(int ms, double level, double noise)
    {
        for (int i = 0; i < ms * 16; ++i) {
            const double t = double(m_samples.size()) / Endpointer::kRate;
            const double syllable = i % 4800 < 3520 ? 1 : 0;
            m_random = m_random * 1103515245u + 12345u;
            const double hiss = (double(m_random >> 16 & 0x7fff) / 16384.0 - 1) * 1.7 * noise;
            m_samples.push_back(int16_t(std::lround(
                level * syllable * std::sin(2 * M_PI * 300 * t) + hiss)));
        }
        return *this;
    }

    std::vector<int16_t> m_samples;
    unsigned m_random = 1;
};

bool near(size_t samples, int ms, int slack)
{
    return std::abs(int(samples / 16) - ms) <= slack;
}

bool kinds(const std::vector<std::pair<Event, int>> &events, const std::vector<Event> &wanted)
{
    if (events.size() != wanted.size())
        return false;
    for (size_t i = 0; i < wanted.size(); ++i)
        if (events[i].first != wanted[i])
            return false;
    return true;
}

} // namespace

int main()
{
    {
        Endpointer d;
        const auto e = Sound().room(9000).hear(d);
        check(kinds(e, {Event::Silence}) && e[0].second == 7000, "a quiet room is silence");
        check(!d.speaking(), "and nobody spoke");
    }
    {
        Endpointer d;
        const auto e = Sound().room(800).speech(1500).room(2000).hear(d);
        check(kinds(e, {Event::Started, Event::Paused, Event::Ended}), "one phrase");
        check(near(d.begin(), 500, 120), "begins a little before the voice");
        check(near(d.end(), 2660, 160), "ends a little after it");
    }
    {
        Endpointer d;
        const auto e = Sound().room(600).speech(900).room(600).speech(900).room(1500).hear(d);
        check(kinds(e, {Event::Started, Event::Paused, Event::Resumed, Event::Paused, Event::Ended}),
              "a pause for thought does not end it");
        check(near(d.end(), 3360, 160), "and both halves are kept");
    }
    {
        Endpointer d;
        const auto e = Sound().speech(1200).room(2000).hear(d);
        check(kinds(e, {Event::Started, Event::Paused, Event::Ended}), "speaking at once");
        check(d.begin() == 0, "keeps the very beginning");
    }
    {
        Endpointer d;
        const auto e = Sound().room(1000).speech(40).room(7000).hear(d);
        check(kinds(e, {Event::Silence}), "a click is not speech");
    }
    {
        Endpointer d;
        const auto e = Sound().room(1000, 12).speech(1500, 220, 12).room(2000, 12).hear(d);
        check(kinds(e, {Event::Started, Event::Paused, Event::Ended}), "a noisy room");
    }
    {
        Endpointer d;
        const auto e = Sound().room(9000).hum(1600).hear(d);
        check(kinds(e, {Event::Silence}), "the hum of waking hardware is not speech");
    }
    {
        Endpointer d;
        const auto e = Sound().room(700).speech(1500, 70).room(2000).hum(1600).hear(d);
        check(kinds(e, {Event::Started, Event::Paused, Event::Ended}), "a voice over that hum");
        check(near(d.begin(), 400, 120) && near(d.end(), 2560, 160), "is found where it is");
    }
    {
        Endpointer d;
        const auto e = Sound().room(400).speech(25000).hear(d);
        check(!e.empty() && e.back().first == Event::Full && e.back().second == 20000,
              "a speech that never ends is cut off");
    }
    return failures ? 1 : 0;
}
