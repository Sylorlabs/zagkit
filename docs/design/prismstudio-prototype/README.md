# PrismStudio × Zagkit — interactive prototypes

Two self-contained prototypes served over a local port. Nothing to install.

```sh
cd docs/design/prismstudio-prototype
python3 -m http.server 4173 --bind 127.0.0.1
# then open http://127.0.0.1:4173/
```

## What is real

**workbench/** — the application shell and its behaviour:
- select (click, shift-click, marquee-free), drag to move with 0.25 mm snapping, arrow-key nudging
- route tool: click port → click second port → waveguide created
- measure tool: two clicks → distance, Δx, Δz
- place tool: arm a component from the library, click in the viewport
- outliner: groups, expand/collapse, visibility, double-click rename, warning badges
- properties: scrubbable numeric fields, typed entry, material select, port + validation rows
- timeline: play/pause/step/reset, draggable playhead, zoom, per-part signal lanes
- menus, command palette (⌘K), toasts, dialogs, keyboard shortcuts
- undo/redo history, localStorage persistence, autosave, export JSON
- WebGL2 viewport: one key light, PCF shadow map, ACES tonemap, wire/solid/x-ray, orbit/pan/zoom

Run `workbench/?selftest=1` for the built-in smoke test (16 checks).

**showcase/** — the visual system with live controls:
- liquid glass: SDF bevel → normal → backdrop displacement, RGB dispersion, adaptive tint with contrast readout
- lighting: azimuth/zenith/intensity sliders, material presets, real shadows
- elevation tiers with the two-layer shadow pair
- control set: buttons, inputs, toggles, segmented, numeric fields, feedback
- spring motion (three temperaments), full icon set

## Conventions

Row rhythm 22 px, 1 px hairlines, one accent, matte low-chroma materials, mono numerals with units.
Glass appears only on floating chrome. Measurements are documented in `../shell-review.html`.

## Provenance

HTML/CSS/JS is the *decision surface*, not the renderer. Zagkit will re-implement the same
layout and shaders on its own render IR; the tokens in `shared/tokens.css` are the values that port.
