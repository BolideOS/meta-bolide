#!/usr/bin/env python3
"""The whole service on private buses, with a recording instead of a voice.

    test_session.py SERVICE MODEL PHRASE.wav "what it says"

Needs python3-gobject. powerd, the display service and the
music player are stand-ins that write down what they were asked. The recording
is 16 kHz mono; nothing is played and no microphone is opened.
"""
import array
import math
import os
import random
import re
import subprocess
import sys
import tempfile
import time
import unittest
import warnings
import wave

from gi.repository import Gio, GLib

SERVICE, MODEL, PHRASE, TEXT = sys.argv[1:5]
NAME = "org.bolideos.Dictation"
PATH = "/org/bolideos/Dictation"


def words(text):
    return re.sub(r"[^a-z0-9' ]", "", text.lower()).split()


def voice(path):
    """The recording without the silence before and after it."""
    with wave.open(path) as source:
        samples = array.array("h", source.readframes(source.getnframes()))
    quiet = max(samples) / 20
    loud = [i for i, v in enumerate(samples) if abs(v) > quiet]
    return samples[loud[0]:loud[-1]].tobytes()


def sound(name, *parts):
    """A WAV file of parts: seconds of near silence, a file, "noise" or "hum"."""
    path = os.path.join(TMP, name)
    with wave.open(path, "wb") as out:
        out.setparams((1, 2, 16000, 0, "NONE", ""))
        for part in parts:
            if part == "noise":
                rng = random.Random(1)
                out.writeframes(array.array("h", (rng.randint(-900, 900) for _ in range(6000))).tobytes())
            elif part == "hum":
                out.writeframes(array.array("h", (
                    int(900 * min(1, i / 800, (8000 - i) / 800) * math.sin(2 * math.pi * 235 * i / 16000))
                    for i in range(8000))).tobytes())
            elif isinstance(part, str):
                out.writeframes(voice(part))
            else:
                out.writeframes(b"\1\0\0\0\xff\xff\0\0" * int(part * 4000))
    return path


STAND_INS = {
    "/org/bolideos/powerd": """<node><interface name='org.bolideos.powerd.ProfileManager'>
        <method name='RequestInteractionBoost'><arg type='i' direction='in'/>
            <arg type='b' direction='out'/></method></interface></node>""",
    "/com/nokia/mce/request": """<node><interface name='com.nokia.mce.request'>
        <method name='req_display_blanking_pause'/>
        <method name='req_display_cancel_blanking_pause'/></interface></node>""",
}
CALLS = []


def stand_in(bus):
    def called(_bus, _sender, _path, _interface, method, _args, call):
        CALLS.append(method)
        call.return_value(GLib.Variant("(b)", (True,)) if method == "RequestInteractionBoost" else None)

    for path, xml in STAND_INS.items():
        bus.register_object(path, Gio.DBusNodeInfo.new_for_xml(xml).interfaces[0], called)
    for name in ("org.bolideos.powerd", "com.nokia.mce"):
        bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                      "RequestName", GLib.Variant("(su)", (name, 0)), None, 0, 1000)


class Client:
    def __init__(self, wav, model=MODEL):
        self.events = []
        self.until = lambda signal, value: False
        self.loop = GLib.MainLoop()
        self.watch = BUS.signal_subscribe(NAME, NAME, None, PATH, None, 0,
                                          lambda b, n, p, i, signal, args: self.hear(signal, args[0]))
        self.process = subprocess.Popen([SERVICE, "--model", model, "--input", wav])
        while not BUS.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus",
                                "org.freedesktop.DBus", "NameHasOwner",
                                GLib.Variant("(s)", (NAME,)), None, 0, 1000)[0]:
            time.sleep(0.01)

    def hear(self, signal, value):
        self.events.append((time.monotonic(), signal, value))
        if self.until(signal, value):
            self.loop.quit()

    def call(self, method):
        BUS.call_sync(NAME, PATH, NAME, method, None, None, 0, 5000)

    def run(self, until, seconds=30):
        self.until = until
        timer = GLib.timeout_add_seconds(seconds, self.loop.quit)
        self.loop.run()
        GLib.source_remove(timer)

    def rest(self, seconds=30):
        self.run(lambda s, v: (s, v) == ("State", "idle"), seconds)

    def said(self, signal):
        return [str(v) for _, s, v in self.events if s == signal]

    def when(self, signal, value=None):
        return next(t for t, s, v in self.events if s == signal and value in (None, v))

    def stop(self):
        try:
            return self.process.wait(12)
        finally:
            self.close()

    def close(self):
        BUS.signal_unsubscribe(self.watch)
        self.watch = 0
        self.process.kill()
        self.process.wait()


class Session(unittest.TestCase):
    def setUp(self):
        CALLS.clear()
        self.client = None

    def tearDown(self):
        if self.client and self.client.watch:
            self.client.close()

    def listen(self, *parts, **kw):
        self.client = Client(sound("in.wav", *parts), **kw)
        self.client.call("Start")
        return self.client

    def test_phrase(self):
        c = self.listen(0.5, PHRASE, 9)
        c.rest()
        # A fast computer has the answer before the phrase counts as over.
        self.assertEqual([s for s in c.said("State") if s != "working"],
                         ["starting", "listening", "idle"])
        self.assertEqual([words(t) for t in c.said("Result")], [words(TEXT)])
        self.assertEqual(c.said("Failed"), [])
        self.assertGreater(max(map(int, c.said("Level"))), 40)
        GLib.timeout_add(300, c.loop.quit)
        c.loop.run()
        self.assertIn("RequestInteractionBoost", CALLS)
        self.assertEqual(CALLS.count("req_display_blanking_pause"), 2)
        self.assertEqual(CALLS[-1], "req_display_cancel_blanking_pause")
        self.assertEqual(c.stop(), 0)

    def test_second_phrase(self):
        c = self.listen(0.3, PHRASE, 9)
        c.rest()
        c.call("Start")
        c.rest()
        self.assertEqual([words(t) for t in c.said("Result")], [words(TEXT)] * 2)

    def test_going_on_after_a_pause(self):
        c = self.listen(0.3, PHRASE, 0.7, PHRASE, 9)
        c.rest()
        # One longer text; the model may spell a word differently in it.
        self.assertEqual([len(words(t)) for t in c.said("Result")], [2 * len(words(TEXT))])

    def test_finish_early(self):
        c = self.listen(0.3, PHRASE, PHRASE, PHRASE)
        c.run(lambda s, v: s == "Level" and len(c.said("Level")) == 20)
        c.call("Finish")
        asked = time.monotonic()
        c.rest()
        self.assertEqual(len(c.said("Result")), 1)
        self.assertLess(c.when("State", "working") - asked, 0.2)

    def test_silence(self):
        c = self.listen(10)
        c.rest()
        self.assertEqual(c.said("Failed"), ["nothing-heard"])
        self.assertEqual(c.said("Result"), [])

    def test_noise_first(self):
        c = self.listen(0.5, "noise", 1.1, PHRASE, 9)
        c.rest()
        self.assertEqual([words(t) for t in c.said("Result")], [words(TEXT)])
        self.assertEqual(c.said("Failed"), [])

    def test_hum_is_no_word(self):
        # The model writes "Mm".
        c = self.listen(0.5, "hum", 1.1, PHRASE, 9)
        c.rest()
        self.assertEqual([words(t) for t in c.said("Result")], [words(TEXT)])

    def test_only_noise(self):
        c = self.listen(0.5, "noise", 9)
        c.rest()
        self.assertEqual(c.said("Result"), [])
        self.assertEqual(c.said("Failed"), ["nothing-heard"])

    def test_cancel(self):
        c = self.listen(0.3, PHRASE, 9)
        c.run(lambda s, v: s == "Level")
        c.call("Cancel")
        c.rest()
        self.assertEqual(c.stop(), 0)
        self.assertEqual(c.said("Result") + c.said("Failed"), [])

    def test_start_again_while_busy(self):
        c = self.listen(0.3, PHRASE, 9)
        c.run(lambda s, v: len(c.said("Level")) == 15)
        c.call("Start")
        c.run(lambda s, v: s == "Result")
        self.assertEqual(c.said("State")[:5], ["starting", "listening", "idle", "starting", "listening"])
        self.assertEqual([words(t) for t in c.said("Result")], [words(TEXT)])

    def test_display_off(self):
        c = self.listen(0.3, PHRASE, 9)
        c.run(lambda s, v: s == "Level")
        SYSTEM.emit_signal(None, "/com/nokia/mce/signal", "com.nokia.mce.signal",
                           "display_status_ind", GLib.Variant("(s)", ("off",)))
        self.assertEqual(c.stop(), 0)

    def test_caller_leaves(self):
        self.client = Client(sound("in.wav", 9))
        subprocess.check_call(["busctl", "--user", "call", NAME, PATH, NAME, "Start"],
                              stdout=subprocess.DEVNULL)
        self.assertEqual(self.client.stop(), 0)

    def test_no_model(self):
        c = self.listen(9, model="/nowhere.gguf")
        c.run(lambda s, v: s == "Failed")
        self.assertEqual(c.said("Failed"), ["no-model"])

    def test_bad_model(self):
        bad = os.path.join(TMP, "bad.gguf")
        with open(bad, "wb") as f:
            f.write(b"not a model" * 1000)
        c = self.listen(0.3, PHRASE, 9, model=bad)
        c.run(lambda s, v: s == "Failed")
        self.assertEqual(c.said("Failed"), ["no-model"])


def private_bus(variable):
    daemon = subprocess.Popen(["dbus-daemon", "--session", "--nofork", "--print-address"],
                              stdout=subprocess.PIPE, text=True)
    os.environ[variable] = daemon.stdout.readline().strip()
    return daemon


if __name__ == "__main__":
    warnings.filterwarnings("ignore", category=DeprecationWarning)
    with tempfile.TemporaryDirectory() as TMP:
        daemons = [private_bus("DBUS_SESSION_BUS_ADDRESS"), private_bus("DBUS_SYSTEM_BUS_ADDRESS")]
        try:
            BUS, SYSTEM = Gio.bus_get_sync(Gio.BusType.SESSION), Gio.bus_get_sync(Gio.BusType.SYSTEM)
            stand_in(SYSTEM)
            unittest.main(argv=sys.argv[:1] + sys.argv[5:], verbosity=2, warnings="ignore")
        finally:
            for daemon in daemons:
                daemon.kill()
