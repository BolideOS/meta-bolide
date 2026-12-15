#!/usr/bin/env python3
"""Generate bolide-alarm.wav, the tone the alarm companion loops.

Four short two-partial beeps and a pause: a pattern that stays recognisable
on a watch speaker, which reproduces little below ~600 Hz.
Run: python3 gen-alarm-tone.py bolide-alarm.wav
"""
import math
import struct
import sys
import wave

RATE = 16000
BEEP_MS, GAP_MS, PAUSE_MS, BEEPS = 150, 90, 560, 4
FUNDAMENTAL_HZ = 1760
RAMP_MS = 6
PEAK = 0.85


def beep(ms):
    n = RATE * ms // 1000
    ramp = RATE * RAMP_MS // 1000
    out = []
    for i in range(n):
        t = i / RATE
        s = 0.7 * math.sin(2 * math.pi * FUNDAMENTAL_HZ * t)
        s += 0.3 * math.sin(2 * math.pi * FUNDAMENTAL_HZ * 1.5 * t)
        edge = min(i, n - 1 - i)
        gain = min(1.0, edge / ramp) if ramp else 1.0
        out.append(int(PEAK * gain * s * 32767))
    return out


def silence(ms):
    return [0] * (RATE * ms // 1000)


def main(path):
    samples = []
    for k in range(BEEPS):
        samples += beep(BEEP_MS)
        if k != BEEPS - 1:
            samples += silence(GAP_MS)
    samples += silence(PAUSE_MS)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(struct.pack("<%dh" % len(samples), *samples))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "bolide-alarm.wav")
