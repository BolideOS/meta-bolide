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
