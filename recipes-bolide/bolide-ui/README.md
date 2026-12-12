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

Run the module contract and the exact-revision source audit from this recipe:

```sh
./tests/test-bolide-ui.sh
./tests/test-asteroid-ui-scale.sh
```

The second command uses the cached Asteroid Git mirrors below
`asteroid/build/downloads/git2` by default. Set `ASTEROID_DOWNLOADS` to override
that location. It rejects patch fuzz, drift from the recorded revision, an
unscaled readable text site, and missing package/runtime wiring.
