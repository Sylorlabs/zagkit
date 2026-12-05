# W7: the ZagKit public API (`zk`)

**Goal.** A cheap model writes a correct, premium-looking screen on the first try, the way it does with HTML + Tailwind or SwiftUI. Everything stays 100% Zag; the only host calls are window and present.

**Evidence.**
- [AUDIT.md](AUDIT.md): 15 spacing errors in the Control Centre, 7 in the kit gallery, and about 1,250 raw numbers.
- `ui/stack.zag` and `tests/w7_stack.zag`: the layout core, compiling and passing.
- `tools/zagkit_lint.py`: the lint prototype. All three examples in §9 lint clean (0 findings).

## 0. Decisions

| # | Decision | Why |
|---|---|---|
| D1 | **One import, one prefix:** `@import("zagkit/zk.zag") as zk`. Apps never import `render/`, `ui/`, `kit/` or `gfx/` directly. | The model sees one vocabulary. Two stacks today means two answers to every question. |
| D2 | **Declare, then lay out, then draw** (Clay-style immediate declaration with deferred layout). Each frame the app calls `open … close` in order; `zk` measures, arranges and draws at the end of the frame. | There is no hand-placed coordinate anywhere, so the C1–C15 class of bug cannot be written. It needs no closures (Zag has none), no retained-tree diffing and no ids for static UI. Proven in `ui/stack.zag`: two linear passes, no recursion, no per-frame allocation. |
| D3 | **Spacing, sizes, radii, type and colour are enum tokens.** There is no numeric parameter in the public layout API. | A model cannot invent 14 or 23 pt. Tailwind-aligned names (`Space.sp4` = Tailwind `gap-4` = 16 pt) reuse what the model already knows. |
| D4 | **Value in, value out:** `s.night = zk.toggle(ui, "Night Shift", s.night)`. `zk.Ui` owns all widget state (springs, scroll, text buffers). | Taking `&app.*.field` through a borrow is a shared borrow in edition 2027 (centre.zag already works around this). With value in, value out, app code never handles a pointer. It is React's controlled-component shape. |
| D5 | **Modifiers act on the node just opened, added or closed** (`zk.fill_w(ui)`, `zk.align(ui, …)`). There are no options structs. | znc ignores struct field defaults: `S{ .a = 1 }` leaves the other fields at 0 or garbage (repro below), so `Stk{ .gap = … }` is unsafe. Trailing modifiers read like SwiftUI. |
| D6 | **The guard rail is a lint plus a runtime audit, not the type checker alone.** | znc type-checks enums on `let` and struct fields, but **not on call arguments**: `zk.vstack(ui, 5, …)` compiles (repro below). |
| D7 | **One engine:** `zk` draws through `render/` (GPU, with its bit-exact CPU fallback). `kit/` freezes, then migrates (§8). | `render/` has the glass, HDR, dithering and 2x text. `kit/` has the breadth (rows, composer, markdown, text edit, scroll), and those algorithms move across. |
| D8 | **Components own their anatomy.** Insets, row metrics, label centring, separators and concentric radii are decided once, inside the component. | The audit's errors are all anatomy chosen per call site (14 vs 16 vs 19 pt insets, `+5.5` centring ×8). |

### znc facts the design is built around (all reproduced this session)

| Fact | Consequence |
|---|---|
| A struct literal ignores field defaults: `O{ .f = 9.0 }` gives `a..e = 0` (they should be 1..5), and sometimes garbage. | No options structs (D5). File it as a znc bug. |
| `let s: Space = 3` is E0203, but `f(3)` with an enum parameter compiles (as variant #3), and so does a struct parameter given an int. | The lint is mandatory (Z002). File it as a znc bug. When fixed, the tokens become fully compile-checked with no API change. |
| Every non-byte pointer element is 8 bytes. | Arena nodes are all `i64`/`f64` (`ui/stack.zag` `Node`). |
| No closures, no generics. Fn pointers exist. | `open … close` pairs; the app loop is a plain `while`. |
| An empty `{ }` fn body is dropped; `as` is reserved; a shadowed parameter reads garbage. | These go in the cheatsheet's "compiler gotchas" (5 lines). |

## 1. App shape (the whole skeleton)

```zag
@import("zagkit/zk.zag") as zk

struct State { night: bool, brightness: f64, tab: i32, }

fn view(ui: @borrows_mut *zk.Ui, s: State) State {
    let n: State = s;
    zk.screen(ui);                       // safe-area root: vstack, fill
        zk.nav_bar(ui, "Home");
        n.night = zk.toggle(ui, "Night Shift", n.night);
    zk.close(ui);
    return n;
}

fn main() i32 {
    let ui: zk.Ui = zk.ui_new(zk.Device.desktop);     // .phone .tablet .desktop
    let s: State = State{ .night = false, .brightness = 0.6, .tab = 0 };
    while (zk.frame(&ui)) { s = view(&ui, s); }       // events in, present out
    zk.ui_free(&ui);
    return 0;
}
```

`zk.frame` presents the previous frame, pumps input and begins a new declaration. Clicks resolve against last frame's layout (a stable UI moves 0 pt between frames; the same contract as `ui.Ctx` today). Ids are the call path (structural identity, as in SwiftUI); inside loops, call `zk.key(ui, i)` first.

## 2. Layout

| Call | Meaning | CSS / Tailwind | SwiftUI |
|---|---|---|---|
| `zk.vstack(ui, gap, pad)` … `zk.close(ui)` | column | `flex flex-col gap-* p-*` | `VStack(spacing:)` + `.padding` |
| `zk.hstack(ui, gap, pad)` | row | `flex gap-* p-*` | `HStack` |
| `zk.zstack(ui, pad)` | layers | `relative` + `absolute inset-0` | `ZStack` |
| `zk.grid(ui, zk.Cols.c3, gap)` / `zk.grid_fit(ui, zk.Dim.d160, gap)` | fixed / auto-fill columns | `grid-cols-3` / `repeat(auto-fill,minmax(160px,1fr))` | `LazyVGrid` |
| `zk.scroll(ui, zk.Axis.vertical)` | scroll container (momentum, rubber band, clipping) | `overflow-y-auto` | `ScrollView` |
| `zk.spacer(ui)` | take the free space | `flex-1` (empty) | `Spacer()` |
| `zk.fill_w(ui)` / `fill_h` / `fill` | grow along the parent's main axis, or span its cross axis | `flex-1` / `w-full` | `.frame(maxWidth: .infinity)` |
| `zk.fixed(ui, zk.Dim.d44, zk.Dim.auto)` | fixed size from the Dim scale | `w-11` | `.frame(width: 44)` |
| `zk.align(ui, zk.Align.center)` | cross axis: `stretch` (default), `start`, `center`, `end` | `items-*` | `alignment:` |
| `zk.justify(ui, zk.Justify.between)` | main axis: `start`, `center`, `end`, `between` | `justify-*` | spacers |
| `zk.pad_xy(ui, x, y)` | different horizontal and vertical padding | `px-* py-*` | `.padding(.horizontal)` |
| `zk.key(ui, i)` | identity inside a loop | `key=` | `ForEach(id:)` |
| `zk.screen(ui)` | root that applies the safe area and the keyboard inset | `min-h-screen` + `env(safe-area-inset-*)` | default |

**Sizing rules (one paragraph the model can hold):**
- Every node hugs its content by default.
- `fill` takes the free space, shared equally.
- `stretch` (the default `align`) makes child *stacks* span the cross axis. Components keep their own size unless told to `fill`.
- If the children do not fit, the stack overflows, and the audit names it (§6).
- Frames snap to device pixels, so there are no fractional hairlines (K4).

**Implementation** (`ui/stack.zag` today, extended in Phase 1):
- Nodes are appended in pre-order to a fixed arena owned by `zk.Ui` (an `@resource` with `@owned` arrays, freed once).
- Measure walks the indices from high to low, so children come before parents.
- Arrange walks from low to high, so a parent's frame is set before its children are visited.
- Text wrap needs the width before the height, so Phase 1 splits arrange per axis, as Clay does: widths (measure, arrange), then wrap text at its final width, then heights (measure, arrange).
- Each node carries a draw record (kind + payload index into a per-frame byte arena, with strings copied in). The draw pass emits `render/` commands in declaration order. Painter's order is depth order, so glass samples whatever was declared before it.

**Why not the alternatives?**
- **A retained tree** (`core/widget.zag`): ids, descriptors and patching for every node. That is ceremony a weak model gets wrong, and nothing in this UI needs it.
- **Pure immediate placement** (today): every widget needs a rect before its siblings are known, so models compute coordinates by hand. That is exactly the bug class in AUDIT.md.

## 3. Tokens

All tokens are enums. Light and dark are automatic. `zk.theme(ui, zk.Appearance.auto)` follows the host and morphs in OKLab as the Control Centre does now.

| Family | Values |
|---|---|
| `Space` (gap, pad) | `none 0`, `sp1 4`, `sp2 8`, `sp3 12`, `sp4 16`, `sp5 20`, `sp6 24`, `sp8 32`, `sp10 40`, `sp12 48`, `sp16 64` (Tailwind numbering) |
| `Dim` (fixed sizes) | `d16 d20 d24 d28 d32 d36 d40 d44 d48 d56 d64 d88 d120 d240 d320`, plus semantic `panel 352`, `sidebar 280`, `sheet 540`, `readable 680` (max text column) |
| `Radius` | `auto` (default: parent radius − parent padding, min `sm`, so corners are always concentric, C14), `none`, `sm 6`, `md 10`, `lg 14`, `xl 20`, `xxl 28`, `full` |
| `Type` (Inter, line heights on the 4 pt grid) | `large_title 34/40 bold`, `title 26/32 semibold`, `title2 22/28 semibold`, `headline 17/24 semibold`, `body 15/20`, `body_strong 15/20 medium`, `callout 14/20`, `label 13/16 semibold` (section labels), `footnote 13/16`, `caption 12/16`, `mono 13/20` |
| `Role` (colour) | `bg`, `surface`, `surface_raised`, `surface_sunken` (platters), `fill` (control tracks), `separator`, `text`, `text_secondary`, `text_tertiary`, `text_on_accent`, `accent`, `success`, `warning`, `danger` |
| `Elev` | `flat`, `raised` (cards), `floating` (panels, dock), `overlay` (sheets, menus). Two-layer shadows tuned per theme. |
| `Motion` (springs) | `snappy` (k520 d30: press, toggle), `smooth` (k240 d26: default), `bouncy` (k260 d20: segmented thumb), `gentle` (k90 d19: hover, theme). With reduced motion every spring becomes `instant`. Components animate their own state changes; apps call `zk.animate(ui, target, zk.Motion.smooth)` only for custom values. |
| `Glass` | `regular` (smoky in dark, milky in light; legible text ≥ 4.5:1 guaranteed), `clear` (more refraction, for media), `thick` (sheets and menus over busy content) |

Every `Role` pair the components use is checked ≥ 4.5:1 (or 3:1 for large text) per theme by a test, not by the app.

## 4. Components

These are the 28 a typical app needs. Each has one call shape; defaults are the premium look.

| Component | Call | Returns |
|---|---|---|
| Text | `zk.text(ui, "Hello", zk.Type.body)`; modifiers `zk.color(ui, zk.Role.text_secondary)`, `zk.truncate(ui)`, `zk.lines(ui, zk.Lines.l2)` | — |
| Number text | `zk.text_pct(ui, v, zk.Type.body)`, `zk.text_int`, `zk.text_time` (format into the frame arena; no allocation) | — |
| Icon | `zk.icon(ui, zk.Icon.sun, zk.Dim.d20)` | — |
| Image | `zk.image(ui, asset, zk.Dim.d88, zk.Radius.md)` (`.png`/`.svg`, fit cover) | — |
| Avatar | `zk.avatar(ui, "MC", zk.Dim.d40)` / `zk.avatar_img(ui, asset, zk.Dim.d40)` | — |
| Badge / pill | `zk.badge(ui, n)`, `zk.pill(ui, "Running", zk.Tone.success)` | — |
| Button | `zk.button(ui, "Apply", zk.Btn.primary)`. Kinds: `primary`, `secondary`, `tinted`, `plain`, `destructive`, `glass`. Height 44 (touch) or 36 (desktop). | `bool` clicked |
| Icon button | `zk.icon_button(ui, zk.Icon.plus, "Add", zk.Btn.plain)` (the label is the accessibility name, required) | `bool` |
| Toggle | `s.on = zk.toggle(ui, "Night Shift", s.on)` | new value |
| Slider | `s.v = zk.slider(ui, s.v)` (0..1) | new value |
| Stepper | `s.n = zk.stepper(ui, s.n, zk.Range.r0_10)` | new value |
| Segmented | `s.sel = zk.segmented(ui, "Light\|Dark\|Auto", s.sel)` (labels separated by `\|`, so no arrays) | new index |
| Picker / menu | `s.sel = zk.picker(ui, "Small\|Default\|Large", s.sel)` | new index |
| Checkbox / radio | `s.ok = zk.checkbox(ui, "Remember me", s.ok)` | new value |
| Text field | `let f: zk.Field = zk.text_field(ui, "Email", "you@example.com")`; `zk.field_text(ui, f)`, `zk.submitted(ui, f)`, `zk.field_clear(ui, f)`. Kinds via `zk.secure(ui)`, `zk.search(ui)`. | handle |
| Progress / spinner | `zk.progress(ui, v)`, `zk.spinner(ui)` | — |
| Divider | `zk.divider(ui)` (insets to the text column automatically, C11) | — |
| Card | `zk.card(ui)` … `close` (surface_raised, `Elev.raised`, pad sp4, gap sp3) | — |
| Section | `zk.section(ui, "Appearance")` … `close` (label + gap sp3) | — |
| Group | `zk.group(ui)` … `close` (inset platter, rows get hairlines) | — |
| Rows | `zk.list_row(ui, zk.Icon.display, "Studio Display", "Thunderbolt", "Main")` → `bool` tapped; `zk.toggle_row(ui, icon, title, v)`, `zk.slider_row(ui, title, lo_icon, hi_icon, v)`, `zk.nav_row(ui, icon, title, value)`, `zk.row(ui)` … `close` for custom content. One anatomy: inset 16, lead 32 tile, gap 12, trail inset 16. | per kind |
| Glass surface | `zk.glass(ui, zk.Glass.regular)` … `close` (pad sp6, gap sp6, radius xxl, `Elev.floating`, pointer specular) | — |
| Sheet | `s.open = zk.sheet(ui, s.open)` … `close` (glass thick, drag to dismiss) | still open |
| Nav bar / tab bar | `zk.nav_bar(ui, "Settings")`, `zk.nav_back(ui, "Back")` → `bool`; `s.tab = zk.tab_bar(ui, "Home\|Chats\|Settings", s.tab)` with `zk.tab_icons(ui, …)` | new tab |
| Toolbar | `zk.toolbar(ui)` … `close` (glass capsule, hstack sp2) | — |
| Chat | `zk.bubble(ui, str, zk.Side.me)`, `zk.typing_dots(ui)`, `let c: zk.Field = zk.composer(ui, "Message")` | handle |
| Markdown | `zk.markdown(ui, str)` (ported from kit/markdown.zag) | — |
| Canvas (escape hatch) | `let f: zk.Frame = zk.canvas(ui, zk.Dim.d88, zk.Dim.d88)`, then raw draw calls *relative to `f`*. Only files under `art/` may do this (lint Z004 exempt). | frame |

The Control Centre's custom pieces (the liquid segmented thumb, dock magnification) become the default behaviour of `segmented` and a `zk.dock` component, not app code.

## 5. Liquid glass as a material

- `zk.glass(ui, preset)` is a container, and `zk.button(…, zk.Btn.glass)` is a control. The roughly 35 fields of `render/glass.zag`'s `Glass` (bevel, ior, vib, gain, milk, legibility …) are set by the preset × theme × state (hover specular, press swell, merge for segmented thumbs). The app never sees them.
- The presets carry their own text contrast. `regular` keeps `Role.text` ≥ 4.5:1 on the darkest and lightest wallpapers in the test set (what loop 3 measured by hand). The audit re-checks it on real pixels in debug builds (§6).
- A preset changes only through the theme file. A model asking for "more blur" gets `Glass.thick`, not a number.

## 6. Guard rails

1. **Types.** All tokens are enums. `let g: zk.Space = 12.0` and `.gap = 3` are E0203 today. Call arguments become checked when znc fixes argument checking.
2. **`tools/zagkit_lint`** (pure Zag; build `tools/build_lint.sh` -> `out/zagkit_lint`, fixtures `tests/run_lint.sh`) runs on app files (not on `render/`, `ui/`, `kit/`, `gfx/`, `core/`, `zk/`, `host/`). Output: `file:line:col Z00x message — fix: ...`; exit 1 on findings. Suppress one finding with a trailing `// lint:allow Z00x`. Files under `art/` get only Z005 and Z006. `tools/zagkit_lint.py` is kept as a parity oracle for Z001-Z004.
   - Z001: raw float literal other than `0.0`/`1.0`/`0.5` → "use a Space./Dim. token, a type role, or let the component size itself". A struct-literal field initialiser (`.level = 0.62`) is data and is allowed.
   - Z002: token parameter given a number or variable → "vstack() argument 2 is `3`: pass a Space.<token> (e.g. Space.sp4)".
   - Z003: raw colour (`srgb(`, `m.v3(`, `0xRRGGBB`) → "use a colour role".
   - Z004: direct `draw.*` / `text.draw*` / `icons.draw` outside `art/` → "use a component inside a stack".
   - Z005: `zk.close` unbalanced against the openers (`screen vstack hstack zstack glass section group scroll card grid sheet ...`) per function.
   - Z006: a zk component declared inside a loop before `zk.key(ui, i)` (the `while (zk.frame(...))` app loop is exempt).
   - Z007: other colour literals: `0xRRGGBBAA`, `"#rrggbb"` strings, `rgb(`/`rgba(`/`hsl(`/`hsla(`/`oklch(`.
   - Z008: app code importing `render/ ui/ kit/ gfx/ core/ zk/ host/` (apps import only `zk.zag`, plus `std:*`).
   - Today it reports 855 findings in centre.zag, 332 in ui/kit.zag and 0 in `demo/zk_display.zag`.
3. **Runtime audit:** `zk.audit(ui)`, on by default in debug builds and with `--audit`. It prints once per distinct problem, naming the node by path and label:
   ```
   AUDIT overflow  screen>scroll>group>row[3] "AirPods Max": subtitle overflows by 12pt -> add zk.truncate(ui) or zk.lines(ui, zk.Lines.l2)
   AUDIT overlap   screen>hstack[2]: "Apply" overlaps "Applies to 2 displays" by 6pt -> put a zk.spacer(ui) between them or zk.truncate the text
   AUDIT target    toolbar>icon_button "Share": 32x32pt < 44pt touch target -> remove zk.fixed or use Btn.plain (pads the hit area)
   AUDIT contrast  glass>text "Synced 2 min ago": 3.9:1 on its backdrop < 4.5:1 -> use Role.text_secondary (not tertiary) on Glass.regular
   AUDIT unclosed  screen>vstack "Settings": 1 stack never closed -> add zk.close(ui) after its last child
   AUDIT key       screen>scroll: 12 rows share one id -> call zk.key(ui, i) first in the loop
   AUDIT a11y      icon_button with empty label -> pass a label: zk.icon_button(ui, zk.Icon.x, "Close", ...)
   ```
   - Overflow and unclosed checks exist in `ui/stack.zag` now (`layout()` returns the count; `overflow(st, id)` gives the points).
   - Off-grid cannot happen by construction, so the audit asserts it instead: every frame edge lies on the device-pixel grid.
   - The touch-target minimum follows `Device`: 44 on phone and tablet, 28 on desktop pointers.
   - Contrast uses the role pair on solid surfaces. On glass it samples the resolved backdrop (debug readback).
4. **Docs examples are tests.** `tests/zk_recipes.zag` builds all ten cheatsheet screens and asserts audit = 0 and lint = 0. A doc that compiles is the strongest prompt there is for a weak model.

## 7. Docs strategy

- **`docs/ZK.md` is the only app-facing doc**, under 300 lines, replacing KIT.md for new code. Its order:
  1. **Eight rules**, the first thing a model reads:
     1. Import only `zagkit/zk.zag as zk`.
     2. Every `open` has a `zk.close(ui)`.
     3. Never type a number for layout: use `zk.Space`, `zk.Dim` or `zk.Radius`.
     4. Never pick a colour: use `zk.Role`.
     5. Controls are value in, value out.
     6. Buttons return `true` on click.
     7. In loops, call `zk.key(ui, i)` first.
     8. Run with `--audit` and fix every line.
  2. The Tailwind/SwiftUI ↔ zk table (§2) and the token table (§3).
  3. The component table (§4).
  4. **Ten copy-paste screens**, each 40 lines or fewer and compile-tested: settings, list → detail, login, chat, dashboard card grid, media player, onboarding, profile, search with results, modal sheet.
  5. Five compiler gotchas.
- **Tone:** no prose paragraphs; tables and code only. Every error message in the lint and audit names the exact fix, so a model can repair from the message alone.
- Add an `AGENTS.md` at the repo root that points to `docs/ZK.md` and says never to use `kit/` or `render/` from app code.

## 8. Unifying the two stacks

| Phase | Work | Gate |
|---|---|---|
| **0 (this pass)** | Audit, this spec, `ui/stack.zag` + `tests/w7_stack.zag`, lint prototype | w7_stack PASS; all existing gates PASS |
| **1: zk core** | `zk.zag` = stack (axis-split passes + text wrap + pixel snap) + `ui.Ctx` input/springs keyed by path id + `ui/type.zag` roles + `Pal` → `Role` + draw records → `render/` (GPU, CPU fallback). Host loop `zk.frame` over the existing `app.zag`/`live.zag` hosts. Port the Display panel only. | Display panel via zk: audit 0, lint 0; still within w5_bake tolerance of today's panel *except* the intended fixes C7/C8/C10/C12 |
| **2: components** | The 28 components (the anatomy from `ui/kit.zag` + `kit/kit.zag`), gallery + goldens per component, `zk.audit`, lint in Zag (if required). Port the whole Control Centre: centre.zag goes from about 1,200 lines to about 300, with the wallpaper and artwork under `art/`. | Control Centre: audit 0, lint 0 outside `art/`; run_w4_gpu / run_w3_glass / w5 frames pass |
| **3: kit migration** | Move renderer-agnostic kit modules (png_decode, svg, markdown, textedit, scroll physics, Lucide icons) to a shared `lib/` drawn through zk. Port each Koryphaios screen to zk, newest first. `kit/` is frozen (bug fixes only); KIT.md gets a deprecation banner. Kit apps move from edition 2026 to 2027. | Each ported screen: its golden passes and audit 0 |
| **4: retire** | Delete the `kit/` public API and `gfx/raster` (the `render/` CPU path plus `x11_cpu` cover the fallback). One doc, `docs/ZK.md`. | All gates; `rg 'k_[a-z]+\(' apps/` is empty |

## 9. Worked examples (proposed API, zero raw numbers)

### 9.1 Control Centre: the Display panel (26 lines)

```zag
fn display_panel(ui: @borrows_mut *zk.Ui, s: Settings) Settings {
    let n: Settings = s;
    zk.glass(ui, zk.Glass.regular);
    zk.fixed(ui, zk.Dim.panel, zk.Dim.auto);
    zk.fill_h(ui);
        zk.text(ui, "Display", zk.Type.title);
        zk.section(ui, "Appearance");
            n.appearance = zk.segmented(ui, "Light|Dark|Auto", n.appearance);
        zk.close(ui);
        n.brightness = zk.slider_row(ui, "Brightness", zk.Icon.sun_lo, zk.Icon.sun_hi, n.brightness);
        n.volume = zk.slider_row(ui, "Sound", zk.Icon.speaker, zk.Icon.speaker_hi, n.volume);
        zk.group(ui);
            n.night = zk.toggle_row(ui, zk.Icon.moon, "Night Shift", n.night);
            n.true_tone = zk.toggle_row(ui, zk.Icon.tone, "True Tone", n.true_tone);
        zk.close(ui);
        zk.spacer(ui);
        zk.divider(ui);
        zk.hstack(ui, zk.Space.sp3, zk.Space.none);
        zk.align(ui, zk.Align.center);
            zk.text(ui, "Applies to 2 displays", zk.Type.footnote);
            zk.spacer(ui);
            if (zk.button(ui, "Apply", zk.Btn.primary)) { n.applied = n.applied + 1; }
        zk.close(ui);
    zk.close(ui);
    return n;
}
```

This removes C7, C8 and C10–C12 by construction:
- The slider glyph slots are symmetric.
- The group insets are 16/16.
- Apply is 44 tall on a token gap.
- The divider rule is one rule.
- The section gaps are measured on boxes that contain no hidden insets.

### 9.2 Settings screen (33 lines)

```zag
fn settings(ui: @borrows_mut *zk.Ui, s: Prefs) Prefs {
    let n: Prefs = s;
    zk.screen(ui);
        zk.nav_bar(ui, "Settings");
        zk.scroll(ui, zk.Axis.vertical);
            zk.vstack(ui, zk.Space.sp8, zk.Space.sp4);
                zk.hstack(ui, zk.Space.sp4, zk.Space.none);
                zk.align(ui, zk.Align.center);
                    zk.avatar(ui, "MC", zk.Dim.d64);
                    zk.vstack(ui, zk.Space.sp1, zk.Space.none);
                        zk.text(ui, "Micah Cooley", zk.Type.headline);
                        zk.text(ui, "Account, iCloud and more", zk.Type.footnote);
                    zk.close(ui);
                zk.close(ui);
                zk.section(ui, "Connectivity");
                    zk.group(ui);
                        n.wifi = zk.toggle_row(ui, zk.Icon.wifi, "Wi-Fi", n.wifi);
                        n.bluetooth = zk.toggle_row(ui, zk.Icon.bluetooth, "Bluetooth", n.bluetooth);
                        if (zk.nav_row(ui, zk.Icon.cellular, "Mobile Data", "On")) { n.page = PAGE_CELLULAR; }
                    zk.close(ui);
                zk.close(ui);
                zk.section(ui, "Display");
                    zk.group(ui);
                        n.text_size = zk.picker_row(ui, zk.Icon.text, "Text Size", "Small|Default|Large", n.text_size);
                        n.bold = zk.toggle_row(ui, zk.Icon.bold, "Bold Text", n.bold);
                    zk.close(ui);
                zk.close(ui);
                if (zk.button(ui, "Sign Out", zk.Btn.destructive)) { n.signed_in = false; }
            zk.close(ui);
        zk.close(ui);
    zk.close(ui);
    return n;
}
```

### 9.3 Chat screen (28 lines)

```zag
fn chat(ui: @borrows_mut *zk.Ui, s: Chat) Chat {
    let n: Chat = s;
    zk.screen(ui);                                    // keyboard inset handled here
        zk.nav_bar(ui, "Ada Lovelace");
        zk.nav_subtitle(ui, "Active now");
        zk.scroll(ui, zk.Axis.vertical);
        zk.stick_to_bottom(ui);
            zk.vstack(ui, zk.Space.sp2, zk.Space.sp4);
                let i: i32 = 0;
                while (i < zk.strings_len(&n.texts)) {
                    zk.key(ui, i);
                    let side: zk.Side = zk.Side.them;
                    if (zk.flags_at(&n.mine, i)) { side = zk.Side.me; }
                    zk.bubble(ui, zk.strings_at(&n.texts, i), side);
                    i = i + 1;
                }
                if (n.typing) { zk.typing_dots(ui); }
            zk.close(ui);
        zk.close(ui);
        let box: zk.Field = zk.composer(ui, "Message");
        if (zk.submitted(ui, box)) {
            zk.strings_push(&n.texts, zk.field_text(ui, box));
            zk.flags_push(&n.mine, true);
            zk.field_clear(ui, box);
        }
    zk.close(ui);
    return n;
}
```

`zk.Strings` / `zk.Flags` are owned, growable app-data lists (an `@resource` with one `@owned` byte arena). Apps keep strings there and never manage `[]u8` lifetimes.

## 10. Open questions (need your call)

1. **Primary target and density.** Desktop pointer (36 pt controls, 28 pt minimum target, web density) or touch (44 pt)? "Target web UI" suggests desktop-web density by default, with `Device.phone` opting into 44. This sets every control height.
2. **Default look.** Should `zk`'s default theme be the Control Centre's liquid glass (aurora, smoky glass) or the kit's quiet graphite + periwinkle? (Both can exist; one must be the zero-tuning default.)
3. **Koryphaios during migration.** Must the kit app keep shipping through Phase 3 (screen-by-screen ports, kit frozen but alive)? Or can it pause and be ported in one go (faster, no dual maintenance)?
4. **znc fixes.** Fix (or file) the two compiler holes: enum and struct types are not checked on call arguments, and struct field defaults are ignored. With them fixed, the token API is fully compile-checked; without them, the lint is load-bearing.
5. **Lint language.** Decided: Zag (see Decisions taken). The Python prototype remains only as a parity oracle.

## Decisions taken (user, 2026-12-04)
- **Density:** per device. `zk.ui_new(Device.desktop)` uses desktop metrics (36 pt controls, 28 pt minimum target, web-like); `.phone` and `.tablet` use touch metrics (44 pt).
- **Default look:** liquid glass. Clear refractive glass over a colourful backdrop, Inter, system blue. The kit's graphite theme stays available as a theme.
- **Koryphaios:** keeps shipping. `kit/` freezes, and Koryphaios moves to `zk` screen by screen.
- **znc bugs** (struct field defaults ignored; enum/struct call arguments not type-checked): fix them in zag-poc with regression tests. The lint stays as the safety net until that lands.
- **Lint language:** Zag (pure-Zag goal). Done: `tools/zagkit_lint.zag` is canonical; `tools/zagkit_lint.py` is the parity oracle.
