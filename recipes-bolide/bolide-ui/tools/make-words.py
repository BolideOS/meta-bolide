#!/usr/bin/env python3
"""Writes files/KeyboardWords.js, the words that the keyboard completes.

  make-words.py en_50k.txt SCOWL_DIR BAD_WORDS > ../files/KeyboardWords.js

en_50k.txt  how often words are said, from FrequencyWords (CC BY-SA 4.0):
            https://github.com/hermitdave/FrequencyWords content/2018/en
SCOWL_DIR   the spelling lists of Debian's package "scowl", which decide what
            is a word and what has a capital: usr/share/dict/scowl
BAD_WORDS   words never to offer, one a line:
            https://github.com/LDNOOBW/List-of-Dirty-Naughty-Obscene-and-Otherwise-Bad-Words
"""
import glob
import re
import sys

COUNT = 20000

# Said all the time, but split in two or missing in the source.
CONTRACTIONS = """
I'm it's don't that's you're I'll can't didn't I've he's let's we're there's
what's I'd doesn't she's they're isn't won't you'll we'll wasn't couldn't
you've wouldn't we've haven't he'll who's here's aren't shouldn't it'll you'd
where's hasn't they'll she'll weren't they've he'd hadn't we'd how's she'd
they'd
""".split()
EXTRA = {
    "app": "app", "apps": "apps", "email": "email", "emails": "emails",
    "wifi": "Wi-Fi", "ok": "OK", "tv": "TV", "usa": "USA", "uk": "UK",
    "checkup": "checkup", "haircut": "haircut", "online": "online",
    "pickup": "pickup", "workout": "workout", "physio": "physio",
    "birthday": "birthday", "webinar": "webinar", "laptop": "laptop",
}
NEVER = re.compile(
    "fuck|shit|bitch|cunt|nigg|whor|slut|porn|dildo|vagina|pussy|asshole|"
    "masturb|orgasm|ejacul|incest|"
    "^(rap(e[ds]?|ing|ists?)|cock(s|suck.*)?|dick(s|head.*)?|tit(s|t.*)|"
    "boobs?|fag(s|got.*)?|arse.*|bastards?|hookers?|nazis?|hitler|retard.*|"
    "horny|pa?edo.*|penis.*|goddam.*)$")
# What is left of "won't" and the like in the source, and noises.
RARE = {"won", "don", "aah", "ahh", "ooh"}


def lists(folder, kinds, biggest):
    words = []
    for kind in kinds:
        for path in glob.glob(f"{folder}/{kind}.*"):
            if int(path.rsplit(".", 1)[1]) <= biggest:
                with open(path, encoding="latin-1") as lines:
                    words += lines.read().split()
    return words


def main(frequencies, scowl, bad):
    plain = set(lists(scowl, ["english-words", "american-words",
                              "british-words"], 60))
    capital = {}
    for word in lists(scowl, ["english-upper", "american-upper",
                              "english-proper-names", "american-proper-names"],
                      60):
        if word.isascii() and word.isalpha():
            capital.setdefault(word.lower(), word)
    with open(bad, encoding="utf-8") as lines:
        never = {line.strip().lower() for line in lines}

    found = [w for w in CONTRACTIONS]
    seen = {w.lower() for w in found}
    with open(frequencies, encoding="utf-8") as lines:
        for line in lines:
            word = line.split(" ")[0]
            if word in seen or word in RARE or word in never or NEVER.search(word):
                continue
            if word in EXTRA:
                shown = EXTRA[word]
            elif word == "i":
                shown = "I"
            elif len(word) == 1 and word != "a":
                continue
            elif word in plain and word.isascii():
                shown = word
            elif word in capital and len(word) > 2:
                shown = capital[word]
            else:
                continue
            seen.add(word)
            found.append(shown)
            if len(found) == COUNT:
                break
    found += [shown for word, shown in EXTRA.items() if word not in seen]
    found += ["won", "Don"]
    # The contractions are as common as the words around them.
    top, rest = found[:len(CONTRACTIONS)], found[len(CONTRACTIONS):]
    ranked = []
    for i, word in enumerate(rest):
        ranked.append(word)
        if top and i % 4 == 3:
            ranked.append(top.pop(0))

    groups = {}
    for word in ranked:
        key = word.lower()
        groups.setdefault(key[0], []).append(
            key if key == word else f"{key}={word}")
    print("""// Made by tools/make-words.py: English words by their first letter, the most
// used first, as "word" or "word=How it is written".
//
// The order comes from FrequencyWords by Hermit Dave, made from OpenSubtitles
// (https://github.com/hermitdave/FrequencyWords), licensed under CC BY-SA 4.0
// (https://creativecommons.org/licenses/by-sa/4.0/), and so is this list. The
// words were chosen and given their capitals with SCOWL, Copyright 2000-2019
// by Kevin Atkinson.
.pragma library

var groups = {""")
    for letter in sorted(groups):
        print(f'"{letter}": "|{"|".join(groups[letter])}|",')
    print("}")


main(*sys.argv[1:])
