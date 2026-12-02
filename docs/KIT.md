# ZagKit kit — cheatsheet

ZagKit's app-facing toolkit lives in `kit/` (widgets), `gfx/` (rasterizer, fonts, motion, window) and `platform/` (fs, net). It is pure Zag: no HTML, JS, C or AppKit widgets. The only host calls are the window/present path.

## Using it from an app

```
my-app/
  zag.mod          # edition = "2026"  (required: the kit fails the 2027 checker today)
  zagkit -> /path/to/Zagkit            # symlink
  appkit.zag       # @import("zagkit/kit/kit.zag") + your tabs, actions, assets
  main.zag
```

Imports are textual and resolved relative to the importing file. Always import kit files through the `zagkit/` symlink, so every path normalizes to the same file. Build and run from the app directory; fonts are found at `zagkit/gfx/fonts/`.

## Frame model

```zag
let fc: *Faces = faces_new(); faces_load(fc);
let ui: *Ui = ui_new(DEV_IPHONE, theme_kintsugi(), fc);   // DEV_SMALL / DEV_IPAD
ui_begin(ui);                 // clears hits + surface
// ... draw widgets in logical points; interactive ones record a Hit ...
let i: i32 = hit_test(ui, x, y);   // topmost hit -> ui.hits[i].act / .arg
```

Every interactive widget records `{rect, id, role, state, act, arg, label}`. That record drives both the router and the accessibility/semantics audit, and it must be at least 44pt in both directions (`TOUCH_MIN`).

## Assets: PNG and SVG images and icons (no per-app loaders)

```zag
let LOGO: i32 = asset_add(ui.assets, "assets/logo.png");  // once; idempotent
k_image(ui, LOGO, x, y, 40, 40, FIT_CONTAIN);           // FIT_FILL / FIT_COVER
k_image_tint(ui, MONO, x, y, 20, 20, ui.th.accent);     // alpha mask, any colour
k_icon_png(ui, MONO, cx, cy, 20.0, ui.th.text2);        // same shape as k_icon
if (k_image(...) != PNG_OK) { /* draw a fallback */ }   // missing files draw nothing
```

- The asset table grows as needed, so a whole logo set (hundreds of files) can be registered.
- `k_image` draws a monochrome SVG (every fill `currentColor`) in `th.text1`, like `currentColor` on the web; `k_image_tint` picks any other colour.
- `k_icon_png` fits the asset's opaque bounds into the 20/24 live area a Lucide glyph uses, so padded art (Android adaptive icons) sits at the same optical size as `k_icon`. `k_image_src(ui, id, sx, sy, sw, sh, x, y, w, h, fit, tint, alpha)` blits any source rect.
- `asset_mono(ui.assets, id)` is 1 for a monochrome SVG. A list row with `r.lead = LEAD_IMAGE; r.icon = id; r.tint = -1` draws colour logos as-is and tints mono marks to `th.text1` automatically, so one call handles both kinds of brand mark in light and dark themes.
- Decoding happens on first draw. The scaled, premultiplied copy is cached per asset, so steady frames only blend.
- `ui.assets.root` prefixes relative paths, for example an iOS bundle's resource dir.
- PNG support covers 8-bit gray, RGB, palette, gray+alpha and RGBA, non-interlaced. 16-bit and interlaced files return typed errors.
- SVG: register a path ending in `.svg` and every call above works unchanged. `kit/svg.zag` rasterizes it once at `SVG_ASSET_PX` (160 px on the longer side), and the asset cache scales that copy. To decode an SVG directly, call `svg_decode(bytes, size_px)` or `svg_decode_file(path, size_px)`. Both return a `PngImg` (RGBA8 straight alpha) with `err`/`msg` set on malformed input.
  - Supported elements: `viewBox` (or pixel `width`/`height`), `g`, `path` (all commands, relative forms, arcs), `circle`, `ellipse`, `rect` (with `rx`/`ry`), `polygon`, `polyline`.
  - Paint: `fill` as `#rgb[a]`, `#rrggbb[aa]`, `rgb()`/`rgba()`, CSS named colours, `none`, `currentColor` and `url(#gradient)`. Also `fill-opacity`, `opacity`, `fill-rule` (nonzero/evenodd), `transform`, `style="fill:..."`, and inheritance through groups.
  - Gradients: linear and radial (no focal point), in user-space or bounding-box units, with `gradientTransform` and href'd stops.
  - `currentColor` decodes as black; `k_image` then paints it `th.text1` and `k_image_tint` any colour. `img.mono == 1` means every fill was `currentColor`.
  - Not drawn: strokes, `clip-path`, `mask`, `filter`, text and `<use>`. Clipped or filtered groups draw unclipped and unfiltered.
  - Speed: a 24-unit logo decodes in 1–3 ms at 128 px, and all 861 Lobehub provider logos decode without error.
- Line icons: `k_icon(ui, IC_*, cx, cy, size, rgb)` uses 72 bundled Lucide glyphs (`kit/icons_gen.zag`). To add more, put names in `tools/gen_icons.ts`, run `bun tools/gen_icons.ts`, then add the `IC_*` constants in `kit/kit.zag`.

## Effects: motion and light, one call each (`kit/fx.zag`)

```zag
k_activity(ui, ACTV_THINKING, cx, cy, 18.0, ui.th.accent);    // live status glyph
k_shimmer(ui, ui.fm, "Thinking", x, base, TY_SM, text3, text1); // light sweep over text
k_ping(ui, cx, cy, 16.0, ui.th.error);        // expanding ring ("live", Stop)
k_breathe(ui, x, y, w, h, R_FULL, ui.th.warning);  // pulsing glow (waiting on you)
k_dots(ui, cx, cy, 3.0, ui.th.text2);         // typing / streaming dots
k_orbit(ui, cx, cy, 20.0, ui.th.accent);      // comet ring around a running avatar
k_glow(ui, x, y, w, h, r, rgb, 12, 80);       // coloured soft glow outside a shape
k_aura(ui, cx, cy, 200.0, ui.th.accent, 24);  // ambient radial light (dithered)
k_aura_rr(ui, x, y, w, h, r, cx, cy, 200.0, rgb, 24); // same, kept inside a rounded rect (antialiased SDF clip)
k_backdrop(ui, x, y, w, h, 10, ui.th.s0, 110); // liquid glass + soft shadow over what is drawn (separable Gaussian, sigma = radius/2)
k_skeleton(ui, x, y, w, h, R_SM);             // loading placeholder with sheen
k_icon_fx(ui, IC_WRENCH, cx, cy, 18.0, rgb, alpha, rot_deg, scale);
```

- **Clock:** the host sets `ui.t` (seconds) before each render. Animated effects set `ui.anim = 1`, and `ui_begin` clears it, so after a render the host keeps redrawing only while something animates. With `ui.t == 0`, as in tests and screenshots, every effect draws its rest pose, so frames stay deterministic. `k_spinner` also spins with the clock.
- **Activity kinds:** `ACTV_THINKING`, `TOOL`, `STREAMING`, `VERIFYING`, `COMPACTING`, `WAITING`, `ASKING`, `DONE`, `ERROR`, `SEARCHING`, `READING`, `WRITING`, `PAUSED` and `IDLE`. `actv_label(kind)` gives the short label, and `actv_active(kind)` is true while work is happening. These are the desktop's animated status icons.
- **Rows:** set `r.actv = ACTV_*`.
  - `LEAD_AVATAR` rows get the orbit ring while the activity is active.
  - `LEAD_ACTIVITY` draws the live glyph as the row's lead.
  - `LEAD_DOT` rows ping.
- **Radius:** `k_rrect` and `k_rrect_a` clamp the radius to half the shorter side, so `R_FULL` always draws a capsule.
- **Icons:** 72 Lucide icons, including activity glyphs (`IC_BULB`, `IC_WRENCH`, `IC_BOOK`, `IC_PEN`, `IC_SCAN`, `IC_HOURGLASS`, `IC_ASK`, `IC_CIRCLE_CHECK`, `IC_CIRCLE_X` …).
- **Gallery:** `out/gallery/fx-gallery*.png` renders every effect at three clock values.

## Styles: shading without hand-stacked draw calls

```zag
k_box(ui, x, y, w, h, st_card(ui));                     // fill + hairline + ELEV_1
let s: Style = st_elevated(ui); s.shadow = ELEV_4;      // tweak a preset
k_box(ui, x, y, w, h, st_grad_v(top, bottom, R_XL));    // vertical gradient
k_box(ui, x, y, w, h, st_grad_h(left, right, R_FULL));  // capsule gradient
```

- `Style` fields: `fill`, `fill2`, `grad` (`GRAD_V` / `GRAD_H`), `alpha`, `radius`, `border`, `shadow` (`ELEV_0`..`ELEV_4`).
- Presets: `st_card` (ELEV_1), `st_elevated` (ELEV_3), `st_sheet` (ELEV_4, R_XXL), `st_chip`, `st_accent`, `st_fill`.
- Elevation reads by three cues, all derived from `shadow`:
  - two shadow layers: a tight key shadow plus a wide, offset ambient one pulled in by a quarter of its blur (CSS negative spread). Strength scales with `theme.shadow_a`.
  - surface lift: when `fill` is one of the theme surfaces `s0..s4`, `k_box` draws it lighter the higher it sits (dark themes, toward white) or whiter (light themes). `elev_fill(ui, rgb, e)` returns that colour. Other fills are untouched.
  - dark themes: a lit top edge on opaque raised boxes. Call it directly with `k_edge_light(ui, x, y, w, h, r, alpha)`.
- Gradients are dithered (TPDF per device pixel on fully covered pixels), so long low-contrast ramps don't band.

## Brand + tabs (data, not code)

```zag
ui_tab(ui, 0, "Home", IC_HOUSE);  ui_tab(ui, 1, "Chats", IC_CHATS);   // up to 8
ui_tab_png(ui, 0, MY_PNG_ICON);   // optional: PNG tab icon, tinted per state
ui.brand = LOGO; ui.brand_mono = "K";   // k_logo / rail header; tile fallback
k_tabbar(ui, sel, badge_tab);  k_rail(ui, sel, badge_tab, ok);
```

## Components

| Area | Calls |
|---|---|
| Chrome | `k_status_bar`, `k_navbar`, `k_large_title`, `k_tabbar`, `k_rail`, `k_home_indicator`, `k_keyboard` |
| Lists | `row_new` + `k_row`, `rows_new` + `k_section` (grouped inset), lead kinds `LEAD_TILE/AVATAR/DOT/ICON/SPIN` |
| Controls | `k_button` (`BTN_PRIMARY/SECONDARY/DESTRUCTIVE/QUIET`), `k_icon_button`, `k_switch`, `k_segmented`, `k_field`, `k_pill`, `k_badge`, `k_progress`, `k_ring_progress`, `k_spinner`, `k_avatar` |
| Chat | `k_bubble_user`, `k_bubble_agent`, `k_composer`, `md_draw` (markdown: headings, lists, code with pan, tables, links) |
| Text | `k_text`, `k_text_c`, `k_text_r`, `k_text_fit`, `k_wrap`/`k_para`, `te_*` editable text (UTF-8, selection, multi-line) |
| Scroll | `sv_begin`/`sv_end` (momentum, rubber band, pull to refresh, virtualization), `Scrolls` set: `scrolls_new`, `scrolls_get(ss, key, pinned)`, `scrolls_step` |
| Paint | `k_rect`, `k_rrect`, `k_rrect4`, `k_rstroke`, `k_ring`, `k_hair`, `k_disc`, `k_shadow`, `k_box`, `k_grad_rrect` |
| Clip | `ui_clip_get` / `ui_clip(x,y,w,h)` / `ui_clip_set` |

## Look (v0.3: quiet neutral)

- The default theme is `theme_graphite()` (dark) or `theme_paper()` (light): neutral greys plus one periwinkle accent (`ACCENT_PERIWINKLE`).
- Components are deliberately quiet:
  - `k_section` draws flat rows with hairlines, not cards.
  - Row icons are plain; there are no coloured tiles.
  - Badges and status tags are neutral, and colour lives only in status dots.
  - The tab bar is a floating glass capsule; the selected tab rides in a glass pill. `ui.tab_glass = 0` gives the old flat bar. `TABBAR_H` is 64 (capsule 56 + float margin).
- Primary buttons deepen the accent when white would fall under 4.6:1 (`accent_keep`, `accent_deep`): dark periwinkle fills at about 0x5360D8. `th.accent` itself is unchanged for text and icons.
- Use the accent for the single primary action and for selection. The primary button carries a faint top-lit gradient; secondary buttons sit on `s3` with `border_bright`.
- Paper deepens periwinkle to `0x5E68E6` so white labels clear 4.5:1.
- `ui_tab_arg(ui, slot, value)` maps tab slots to app screen ids, so you can show a subset of screens as tabs.

## Themes and tokens

- `theme_make(preset, accent)` covers 11 presets (Graphite and Paper plus 9 legacy ones).
- `theme_for(preset)` covers 9 presets (kintsugi, light, midnight, nord, dracula, catppuccin, gruvbox, tokyo, solarized). `accent_main(i)` returns accent colours.
- Spacing: `SP_*`. Radius: `R_SM..R_FULL`. Type sizes: `TY_*`. `TOUCH_MIN = 44`. Breakpoints: `bp_class`, `uses_rail`.

## Action codes

The kit owns action codes 0..63. Apps define their own as `ACT_APP + n`. The legacy Koryphaios codes in that range are declared in the app's `appkit.zag`.

## Tests

`kit/tests/run.sh` runs `t_png` (decoder fixtures), `t_svg` (real provider logos, gradients, fill rules, malformed input, timing, the `.svg` asset path), `t_assets` (registry, fit math, tint and cache pixels, styles, tabs) and `t_widgets` (markdown + text edit in a kit-only program), then renders the gallery to `out/gallery/`.

## Compiler gotchas

- A function with an empty body `{ }` is silently dropped, and callers then fail with "unknown function". Write `{ return; }` for no-op hooks.
- `@import` is only honoured at the top of a file, before the declarations.
- `as` is the cast keyword, so it cannot be a variable name.
- Don't redeclare a parameter with `let` (for example `let r: i32 = imin(r, …)`). The new variable shadows the parameter before its initializer runs, so it reads garbage. Use a new name.
- Kit constants share one namespace with the app: prefix new families (`ACTV_*`, not `AG_*`).
