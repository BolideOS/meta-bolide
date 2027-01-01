# `bolide-ui`

`org.bolide.ui 1.0` is the canonical persisted QML accessibility contract for
BolideOS apps. `UiScale` owns text scale, control-size minimums, and font family
without timers or duplicate storage.

The 9 Asteroid apps visible in the Beluga launcher are covered in
`asteroid-app-coverage.txt`. Eight package-specific overlays adapt explicit text
bindings; shared `qml-asteroid` controls cover common labels, fields, headers,
spinners, switches and icon buttons. Flashlight is the no-text exception and
uses a nearly/full-screen hit target. HRM and Weather document
their fixed-grid or decorative-glyph exceptions in the coverage manifest. The
stock calculator and calendar are replaced by `bolide-calculator` and
`bolide-calendar`, which use `UiScale` directly and are tested in their own
source trees.

`WallpaperBackdrop` paints the user's wallpaper (`/desktop/bolide/background-filename`)
behind an app, darkened by the same 0.65 black scrim as the settings menu. It
decodes the image at 48 px wide, asynchronously, and lets bilinear upscaling
soften it, so there is no blur shader, no offscreen pass and no extra render
cost. The alarm app and presenter use it instead of the flat-mesh triangles.

## The colours

`org.bolide.theme 1.0` holds the themes picked in Settings → Personalization →
Theme, for the shell, its settings and every app. `Theme` has the values of the current
theme and follows the setting by itself, also while an app is open. `AppColors`
turns them into the colours an app draws with, all opaque:

| for | use |
| --- | --- |
| text | `text`, `textSoft`; `accent` for what should stand out |
| rows, bars and lines | `rowFill`, `rowFillActive`, `barFill`, `line` |
| a button | `buttonFill`, pressed `buttonFillPressed`, with `text` on it |
| the main button or block | `primaryFill`, pressed `primaryFillPressed`, with `primaryText` on it |
| text on `accent` | `accentText` |
| a slider or switch | `trackFill`, `trackValue` |
| deleting | `danger`, or `dangerFill`, `dangerFillPressed` with `dangerText` |

`danger` and its kin are the same in every theme. So is any colour that means
something, such as a heart rate zone or the light of the flashlight.
`Application` takes its background from the theme: leave `centerColor` and
`outerColor` alone unless the app needs a fixed one, like the ringing alarm. A
`Canvas` repaints when `Theme.version` changes. `tests/tst_theme.qml` checks
that every theme has all values and keeps text readable on each fill.

## The keyboard

`Keyboard` is the one on-screen keyboard of the watch: the time zone search,
Wi-Fi and Bluetooth passwords and calendar titles all use it, and a new text
box should too. It takes the whole screen. From top to bottom: Cancel and Done,
the text so far with a caret (tap or drag to move it), two suggestions, and
QWERTY keys with Shift (twice for capitals), digits and symbols.

| `mode` | for | what is suggested |
| --- | --- | --- |
| `text` | titles, notes | the caller's `phrases`, then words: completions and close spellings |
| `search` | picking from a list | the caller's two best `choices`, as `{ text, detail }` |
| `password` | passwords | nothing; the text is shown as it is typed |
| `digits` | PINs | nothing |

Load it when a text box is tapped, over everything else, and drop it after:

```qml
Loader {
    id: typing
    anchors.fill: parent
    z: 10
    active: false
    sourceComponent: Keyboard {
        placeholder: "Title"
        onAccepted: form.setTitle(text.trim())   // which ends the Loader
        onCancelled: typing.active = false
    }
}
// typing.active = true; typing.item.begin("the text so far")
```

With `bolide-dictation` installed, `text` and `search` get a microphone key
between Space and 123. It opens `KeyboardVoice` over the keys, listens to one
phrase and types it at the caret; in a search it replaces the text. Without the
package the key is not there. The caller has nothing to do for it.

A quick swipe to the right is Cancel. In `text` and `search` a quick swipe down
is Done; a password or a code is only sent by a tap. In a search the caller
lists everything found once it is accepted, for picking one or several: give
`choices` at least three entries when there are more than two, and Done says
"See all". A spoken search that finds something is accepted at once.

- Inside a `LayerStack` page, give the Loader a parent above the stack. The
  stack takes the touches along its left edge for the back swipe.
- Ending the Loader also ends the running handler, so make it the last thing
  the handler does.
- `KeyboardState.open` is true while a keyboard is on screen. The shell's
  compositor leaves edge swipes to the keys then.

A key is typed when the finger lifts, and a bubble shows it above the finger.
Nothing runs while no finger is down; the only `Timer` repeats backspace while
it is held.

The words are in `KeyboardWords.js`: 20,000, the most used first, made by
`tools/make-words.py`, which names its sources. The ranking comes from
[FrequencyWords](https://github.com/hermitdave/FrequencyWords) (CC BY-SA 4.0).
They are only loaded for `text`, in the background, and nothing that is typed
is stored or leaves the watch.

## Live pushes

When live-pushing a rebuilt `.so` or QML file to a watch (without reflashing),
delete the compiled-QML caches. Image files carry a fixed timestamp, so Qt trusts
the older cache and keeps showing the previous UI. The data-safe archive excludes
`~/.cache`, so it is not carried across a reflash.

- Apps started from the launcher run inside the booster:
  `/home/ceres/.cache/mdeclarativecache_pre_initialized_qapplication/qmlcache`
- Also the app's own directory, for example
  `/home/ceres/.cache/asteroid-alarmclock/asteroid-alarmclock/qmlcache`
- The alarm presenter:
  `/home/ceres/.cache/asteroid-alarmpresenter.so/qmlcache`

Run the module contract and the exact-revision source audits from this recipe:

```sh
./tests/test-bolide-ui.sh
./tests/test-asteroid-ui-scale.sh
./tests/test-alarm-backdrop.sh
```

The second command uses the cached Asteroid Git mirrors below
`asteroid/build/downloads/git2` by default. Set `ASTEROID_DOWNLOADS` to override
that location. It rejects patch fuzz, drift from the recorded revision, an
unscaled readable text site, and missing package/runtime wiring.
