# zk cheatsheet (phase 1)

One import. No numbers. Every `open` gets a `zk.close(ui)`. Run it and fix every `AUDIT` line.

## Rules
1. `@import("zagkit/zk.zag") as zk` (inside this repo: `@import("../zk.zag") as zk`). Never import `render/`, `ui/`, `kit/`, `gfx/`.
2. Every `zk.screen / vstack / hstack / zstack / glass / section / group` is closed by `zk.close(ui)`.
3. Never type a number for layout or colour: `zk.Space.*`, `zk.Dim.*`, `zk.Radius.*`, `zk.Type.*`, `zk.Role.*`.
4. Controls are value in, value out: `n.x = zk.toggle(ui, "X", n.x);`. Buttons return `true` once per click.
5. In a loop, call `zk.key(ui, i)` first.
6. Modifiers (`fill_w`, `fixed`, `align`, `justify`, `pad_xy`, `color`, `radius`, `elevation`) act on the node just opened, added or closed.
7. Check: `python3 tools/zagkit_lint.py app.zag` must say `0 finding(s)`; the run must print `audit=0 (clean)`.

## Skeleton (copy this)
```zag
@import("std:rt")
@import("../zk.zag") as zk

struct State { night: bool, level: f64, }

fn view(ui: @borrows_mut *zk.Ui, s: State) State {
    let n: State = s;
    zk.screen(ui);
        zk.vstack(ui, zk.Space.sp4, zk.Space.sp6);
            zk.text(ui, "Settings", zk.Type.title);
            n.night = zk.toggle(ui, "Night Shift", n.night);
            n.level = zk.slider(ui, n.level);
        zk.close(ui);
    zk.close(ui);
    return n;
}

fn main() i32 {
    let ui: zk.Ui = zk.ui_new(zk.Device.desktop);    // .desktop .tablet .phone
    let s: State = State{ .night = false, .level = 0.5 };
    while (zk.frame(&ui)) { s = view(&ui, s); }
    zk.ui_free(&ui);
    return 0;
}
```
Run: `./app out.png [dark|light] [scale] [verbose]` writes one PNG and prints the audit.

## Layout
| zk | CSS / Tailwind | SwiftUI |
|---|---|---|
| `zk.vstack(ui, gap, pad)` … `zk.close(ui)` | `flex flex-col gap-* p-*` | `VStack` |
| `zk.hstack(ui, gap, pad)` | `flex gap-* p-*` | `HStack` |
| `zk.zstack(ui, pad)` | `relative` + `absolute inset-0` | `ZStack` |
| `zk.screen(ui)` | `min-h-screen` | root |
| `zk.spacer(ui)` | `flex-1` (empty) | `Spacer()` |
| `zk.fill_w(ui)` / `fill_h` / `fill` | `flex-1` / `w-full` | `.frame(maxWidth: .infinity)` |
| `zk.fixed(ui, zk.Dim.panel, zk.Dim.auto)` | `w-[352px]` | `.frame(width:)` |
| `zk.align(ui, zk.Align.center)` (stretch, start, center, end) | `items-*` | `alignment:` |
| `zk.justify(ui, zk.Justify.between)` (start, center, end, between) | `justify-*` | spacers |
| `zk.pad_xy(ui, zk.Space.sp4, zk.Space.sp2)` | `px-4 py-2` | `.padding(.horizontal)` |
| `zk.key(ui, i)` | `key=` | `ForEach(id:)` |

Sizing: nodes hug their content; `fill` shares free space; stacks stretch across by default, components keep their size. Frames snap to device pixels.

## Tokens
| Family | Values |
|---|---|
| `Space` | `none 0, sp1 4, sp2 8, sp3 12, sp4 16, sp5 20, sp6 24, sp8 32, sp10 40, sp12 48, sp16 64` |
| `Dim` | `auto, d16 … d320, panel 352, sidebar 280, sheet 540, readable 680` |
| `Radius` | `auto` (component's own), `none, sm 6, md 10, lg 14, xl 20, xxl 28, full` |
| `Type` | `title 26/32, headline 17/24, body 15/20, body_strong 15/20, label 13/16, footnote 13/16, caption 12/16` |
| `Role` | `text, text_secondary, text_tertiary, text_on_accent, accent, success, warning, danger, separator, fill, surface_sunken` |
| `Elev` | `flat, raised, floating, overlay` |
| `Motion` | `snappy, smooth, bouncy, gentle` (`zk.animate(ui, target, zk.Motion.smooth)`) |
| `Glass` | `regular, clear, thick` |
| `Device` | `desktop` (36 pt controls, 28 pt min target), `tablet`, `phone` (44 / 44) |

## Components (phase 1)
| Call | Returns |
|---|---|
| `zk.text(ui, "Hi", zk.Type.body)` + `zk.color(ui, zk.Role.text_secondary)` | — |
| `zk.text_pct(ui, 0.62, zk.Type.body)` → "62%" | — |
| `zk.icon(ui, zk.Icon.moon, zk.Dim.d24)` | — |
| `zk.glass(ui, zk.Glass.regular)` … `close` (pad 24, gap 24, radius 28, floating) | — |
| `zk.section(ui, "Appearance")` … `close` (label, 12 to content) | — |
| `zk.group(ui)` … `close` (platter; hairlines from the text column) | — |
| `n.on = zk.toggle_row(ui, zk.Icon.moon, "Night Shift", n.on)` / `zk.toggle(ui, "Title", v)` | new bool |
| `n.v = zk.slider_row(ui, "Brightness", zk.Icon.sun_lo, zk.Icon.sun_hi, n.v)` / `zk.slider(ui, v)` | new 0..1 |
| `n.i = zk.segmented(ui, "Light\|Dark\|Auto", n.i)` | new index |
| `if (zk.button(ui, "Apply", zk.Btn.primary)) { … }` (primary, secondary, plain) | clicked |
| `zk.divider(ui)` | — |
| `zk.theme(ui, zk.appearance_at(n.i))` / `zk.theme(ui, zk.Appearance.light)` | — |

Icons: `sun_lo sun_hi speaker speaker_hi moon tone check play pause back forward display headphones keyboard trackpad`.

**Coming (phase 2):** `grid, scroll, card, list_row, nav_row, picker, stepper, checkbox, text_field, progress, spinner, badge, pill, avatar, image, sheet, nav_bar, tab_bar, toolbar, bubble, composer, markdown, canvas, truncate, lines, live window host, theme morph, Type large_title/title2/callout/mono`.

## Example: a settings panel (the Display panel, 34 lines)
```zag
fn display_panel(ui: @borrows_mut *zk.Ui, s: Settings) Settings {
    let n: Settings = s;
    zk.theme(ui, zk.appearance_at(n.appearance));
    zk.screen(ui);
        zk.hstack(ui, zk.Space.none, zk.Space.sp10);
        zk.fill(ui);
        zk.align(ui, zk.Align.start);
            zk.spacer(ui);
            zk.glass(ui, zk.Glass.regular);
            zk.fixed(ui, zk.Dim.panel, zk.Dim.auto);
                zk.text(ui, "Display", zk.Type.title);
                zk.section(ui, "Appearance");
                    n.appearance = zk.segmented(ui, "Light|Dark|Auto", n.appearance);
                zk.close(ui);
                zk.vstack(ui, zk.Space.sp3, zk.Space.none);
                    n.brightness = zk.slider_row(ui, "Brightness", zk.Icon.sun_lo, zk.Icon.sun_hi, n.brightness);
                    n.volume = zk.slider_row(ui, "Sound", zk.Icon.speaker, zk.Icon.speaker_hi, n.volume);
                zk.close(ui);
                zk.group(ui);
                    n.night = zk.toggle_row(ui, zk.Icon.moon, "Night Shift", n.night);
                    n.true_tone = zk.toggle_row(ui, zk.Icon.tone, "True Tone", n.true_tone);
                zk.close(ui);
                zk.divider(ui);
                zk.hstack(ui, zk.Space.sp3, zk.Space.none);
                zk.align(ui, zk.Align.center);
                    zk.text(ui, "Applies to 2 displays", zk.Type.footnote);
                    zk.spacer(ui);
                    if (zk.button(ui, "Apply", zk.Btn.primary)) { n.applied = n.applied + 1; }
                zk.close(ui);
            zk.close(ui);
        zk.close(ui);
    zk.close(ui);
    return n;
}
```

## Example: widgets in a loop (same label -> needs zk.key)
```zag
zk.group(ui);
    let i: i32 = 0;
    while (i < 3) {
        zk.key(ui, i);                                  // first line of the body
        if (zk.button(ui, "Remove", zk.Btn.plain)) { n.removed = i; }
        i = i + 1;
    }
zk.close(ui);
```

Text on glass needs nothing: zk measures every run on the composited frame and, only where the backdrop drops it under 4.5:1, lays a tight scrim under that run.

## Audit messages (fix from the message)
```
AUDIT unclosed  screen>vstack: 1 stack(s) never closed -> add zk.close(ui) after its last child
AUDIT overflow  screen>hstack>text "Thunderbolt, 5K at 60 Hz": text overflows by 52.4pt -> give it room ...
AUDIT target    screen>button "Go": 48.0x20.0pt < 28.0pt target for this Device -> remove zk.fixed on it ...
AUDIT key       screen>toggle_row[1] "Item": shares its id with an earlier widget -> call zk.key(ui, i) first in the loop body
AUDIT contrast  ...>text "...": 3.9:1 on its backdrop < 4.5:1 -> use Role.text ..., or put it on a zk.glass surface
```

## Compiler gotchas (znc, today)
1. Struct literals ignore field defaults: set every field (`State{ .a = 0, .b = false }`).
2. Enum arguments are not type-checked yet: `zk.vstack(ui, 3, …)` compiles as variant 3. Always write `zk.Space.sp3`; the lint (Z002) catches it.
3. No closures, no generics: views are plain functions `fn view(ui, s) S`; loops are `while`.
4. An empty `{ }` function body is dropped; `as` and `switch` are reserved words; never re-declare a parameter's name.
5. Negative literals are written `0 - 1` / `0.0 - x`; every typed pointer element is 8 bytes (apps never need pointers with zk).
