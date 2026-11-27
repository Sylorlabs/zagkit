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

## Assets: PNG images and icons (no per-app loaders)

```zag
let LOGO: i32 = asset_add(ui.assets, "assets/logo.png");  // once; idempotent
k_image(ui, LOGO, x, y, 40, 40, FIT_CONTAIN);           // FIT_FILL / FIT_COVER
k_image_tint(ui, MONO, x, y, 20, 20, ui.th.accent);     // alpha mask, any colour
k_icon_png(ui, MONO, cx, cy, 20.0, ui.th.text2);        // same shape as k_icon
if (k_image(...) != PNG_OK) { /* draw a fallback */ }   // missing files draw nothing
```

- Decoding happens on first draw. The scaled, premultiplied copy is cached per asset, so steady frames only blend.
- `ui.assets.root` prefixes relative paths, for example an iOS bundle's resource dir.
- PNG support covers 8-bit gray, RGB, palette, gray+alpha and RGBA, non-interlaced. 16-bit and interlaced files return typed errors.
- Line icons: `k_icon(ui, IC_*, cx, cy, size, rgb)` uses 49 bundled Lucide glyphs (`kit/icons_gen.zag`). To add more, put names in `tools/gen_icons.ts`, run `bun tools/gen_icons.ts`, then add the `IC_*` constants in `kit/kit.zag`.

## Styles: shading without hand-stacked draw calls

```zag
k_box(ui, x, y, w, h, st_card(ui));                     // fill + hairline + ELEV_1
let s: Style = st_elevated(ui); s.shadow = ELEV_4;      // tweak a preset
k_box(ui, x, y, w, h, st_grad_v(top, bottom, R_XL));    // vertical gradient
k_box(ui, x, y, w, h, st_grad_h(left, right, R_FULL));  // capsule gradient
```

- `Style` fields: `fill`, `fill2`, `grad` (`GRAD_V` / `GRAD_H`), `alpha`, `radius`, `border`, `shadow` (`ELEV_0`..`ELEV_4`).
- Presets: `st_card`, `st_elevated`, `st_sheet`, `st_chip`, `st_accent`, `st_fill`.
- Shadow strength scales with `theme.shadow_a`, so dark and light themes stay balanced.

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
  - The tab bar has no highlight pill; the selected tab is full-strength text.
- Use the accent for the single primary action and for selection.
- `ui_tab_arg(ui, slot, value)` maps tab slots to app screen ids, so you can show a subset of screens as tabs.

## Themes and tokens

- `theme_make(preset, accent)` covers 11 presets (Graphite and Paper plus 9 legacy ones).
- `theme_for(preset)` covers 9 presets (kintsugi, light, midnight, nord, dracula, catppuccin, gruvbox, tokyo, solarized). `accent_main(i)` returns accent colours.
- Spacing: `SP_*`. Radius: `R_SM..R_FULL`. Type sizes: `TY_*`. `TOUCH_MIN = 44`. Breakpoints: `bp_class`, `uses_rail`.

## Action codes

The kit owns action codes 0..63. Apps define their own as `ACT_APP + n`. The legacy Koryphaios codes in that range are declared in the app's `appkit.zag`.

## Tests

`kit/tests/run.sh` runs `t_png` (decoder fixtures), `t_assets` (registry, fit math, tint and cache pixels, styles, tabs) and `t_widgets` (markdown + text edit in a kit-only program), then renders the gallery to `out/gallery/`.

## Compiler gotchas

- A function with an empty body `{ }` is silently dropped, and callers then fail with "unknown function". Write `{ return; }` for no-op hooks.
- `@import` is only honoured at the top of a file, before the declarations.
- `as` is the cast keyword, so it cannot be a variable name.
