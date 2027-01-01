import QtQml 2.12
import "KeyboardWords.js" as Words

// The words that the keyboard offers for the letters typed so far.
QtObject {
    id: root

    readonly property var near: ({
        "q": "wa", "w": "qes", "e": "wrd", "r": "etf", "t": "ryg", "y": "tuh",
        "u": "yij", "i": "uok", "o": "ipl", "p": "ol", "a": "qsz", "s": "adwx",
        "d": "sfec", "f": "dgrv", "g": "fhtb", "h": "gjyn", "j": "hkum",
        "k": "jli", "l": "kop", "z": "axs", "x": "zcs", "c": "xvd", "v": "cbf",
        "b": "vng", "n": "bmh", "m": "nj"
    })

    function wordAt(group, at) {
        var entry = group.slice(at + 1, group.indexOf("|", at + 1))
        return entry.slice(entry.indexOf("=") + 1)
    }

    // The way a whole word is written, or "" when it is none.
    function written(word) {
        var group = Words.groups[word.charAt(0)]
        if (!group)
            return ""
        var at = group.indexOf("|" + word + "|")
        if (at < 0)
            at = group.indexOf("|" + word + "=")
        return at < 0 ? "" : wordAt(group, at)
    }

    // What a word may be that is one slip away: two letters swapped, a
    // neighbouring key, a letter too many or one missing.
    function slips(word) {
        var all = []
        var i, j, before, after
        for (i = 0; i < word.length; ++i) {
            before = word.slice(0, i)
            after = word.slice(i + 1)
            if (after)
                all.push(before + after.charAt(0) + word.charAt(i) + after.slice(1))
            var keys = near[word.charAt(i)] || ""
            for (j = 0; j < keys.length; ++j)
                all.push(before + keys.charAt(j) + after)
            all.push(before + after)
        }
        for (i = 1; i <= word.length; ++i) {
            for (j = 97; j < 123; ++j)
                all.push(word.slice(0, i) + String.fromCharCode(j) + word.slice(i))
        }
        return all
    }

    // Up to COUNT words for what was typed, with its capitals.
    function complete(typed, count) {
        var word = typed.toLowerCase()
        var found = []

        function add(text) {
            if (/^[A-Z]/.test(typed))
                text = text.charAt(0).toUpperCase() + text.slice(1)
            if (typed.length > 1 && typed === typed.toUpperCase())
                text = text.toUpperCase()
            if (text && text !== typed && found.indexOf(text) < 0)
                found.push(text)
        }

        var exact = written(word)
        add(exact)
        for (var i = word.length - 1; i > 0 && i >= word.length - 2; --i)
            add(written(word.slice(0, i) + "'" + word.slice(i)))
        var group = Words.groups[word.charAt(0)] || ""
        var at = -1
        while (found.length < count
               && (at = group.indexOf("|" + word, at + 1)) >= 0) {
            var longer = wordAt(group, at)
            // After a whole word, "s" is typed as quickly as it is chosen.
            if (longer.length > word.length && (!exact || longer !== word + "s"))
                add(longer)
        }
        if (!exact && word.length > 2 && !found.length) {
            var tries = slips(word)
            for (i = 0; i < tries.length && found.length < count; ++i)
                add(written(tries[i]))
        }
        return found.slice(0, count)
    }
}
