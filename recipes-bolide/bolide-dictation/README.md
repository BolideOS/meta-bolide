# `bolide-dictation`

Speech to text for the keyboard's microphone key. It writes down one spoken
English phrase, entirely on the watch; no sound leaves it.

`bolide-dictation-service` is started over D-Bus by `org.bolide.dictation`
(`qml/Dictation.qml`) when the key is tapped, and quits 8 s after the last
phrase. Nothing listens, runs or stays in memory in between.

## One phrase

`org.bolideos.Dictation` on the session bus, `/org/bolideos/Dictation`:

| | |
|---|---|
| `Start() -> b` | listens to one phrase of the caller, and forgets one that was going on; false without a model |
| `Finish()` | enough said, write it down |
| `Cancel()` | forget it; the same happens when the caller leaves the bus |
| `State(s)` | `starting`, `listening`, `working`, `idle` |
| `Level(i)` | loudness in percent |
| `Result(s)` | the text |
| `Failed(s)` | `nothing-heard`, `interrupted` (the screen went off), `no-audio`, `no-model` |

The signals only go to the caller. A phrase ends after one second of silence.
The text is worked out from 0.36 s of silence on, so most of it is ready by
then. Sounds that turn out to be no words (a bump, the vibration motor, "hmm")
are dropped and it keeps listening, for 7 s without a word and 20 s in all.

## Engine and model

[transcribe.cpp](https://github.com/handy-computer/transcribe.cpp) with two
patches: dot products for 32-bit NEON, which ggml leaves to plain C, and a way
to stop a running transcription. The model is NVIDIA's Parakeet 110M (TDT/CTC)
in 4 bits, 86 MB, in a package of its own because of its licence (CC BY 4.0).

Measured on Beluga (4 x Cortex-A7, 1.09 GHz) with clips of 2.2 s and 5.9 s.
The last column is the share of wrong words in 75 short synthetic phrases, 75
with noise, and 73 clips of read English from LibriSpeech's validation set
("3" counts as "three"). That is enough to choose a model, not to compare with
published scores:

| Model | Size | Time | Memory | Wrong words |
|---|---|---|---|---|
| **Parakeet 110M, 4 bits** | 86 MB | 2.2 s, 5.9 s | 190 MB | 4.4 %, 4.0 %, 4.8 % |
| Cohere Transcribe 2.0 Nano, 4 bits | 335 MB | 13.8 s, 32.9 s | 324 MB | 4.0 %, 3.0 %, 2.9 % |
| Moonshine base | | 2.9 s (short clip) | | 9.4 % (quiet) |
| Moonshine tiny | | 1.2 s (short clip) | | 10.1 % (quiet) |

Cohere makes fewer mistakes, but takes about six times as long here, too slow to
wait for after a phrase.

The first phrase needs about 3.5 s before it can listen, because the sound
hardware is off until then. Another one within 8 s starts in 0.2 s.

## Tests

`tests/test_endpointer.cpp` covers where a phrase starts and ends, and
`tests/test_session.py` runs the whole service on the computer, on private
buses and with a recording instead of a voice; its first lines say how.

On the watch, `--input FILE.wav` (16 kHz, mono) replaces the microphone, and
`scripts/watch-regress/run.sh dictation` checks that nothing stays behind.
