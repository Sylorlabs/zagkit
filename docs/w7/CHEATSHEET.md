# zk cheatsheet (phase 2)

One import. No numbers. Every opener gets a `zk.close(ui)`. Run it and fix every `AUDIT` line.

## Rules
1. `@import("zagkit/zk.zag") as zk` (inside this repo: `@import("../zk.zag") as zk`). Never import `render/`, `ui/`, `kit/`, `gfx/`, `core/`, `zk/`, `host/` (lint Z008).
2. Openers, each closed by `zk.close(ui)`: `screen vstack hstack zstack grid scroll glass window card toolbar section section_detail group sheet` (lint Z005).
3. Never type a number for layout or colour: `zk.Space.*`, `zk.Dim.*`, `zk.Radius.*`, `zk.Type.*`, `zk.Role.*`, `zk.Tone.*`.
4. Controls are value in, value out: `n.x = zk.toggle(ui, "X", n.x);`. Buttons and rows return `true` once per tap.
5. In a loop, call `zk.key(ui, i)` first (lint Z006).
6. Modifiers act on the node just opened, added or closed: `fill_w fill_h fill fixed max_w full_width align justify pad_xy color radius elevation truncate lines text_align secure stick_to_bottom tab_icons nav_subtitle dock_running dock_tints tint`.
8. Never size a screen for the desktop yourself: zk caps widths for you (see "Safe widths"). Write the phone layout; it looks intentional on a desktop window too.
7. Check: `./tools/build_lint.sh && out/zagkit_lint app.zag` must print `0 finding(s)`; the run must print `audit=0 (clean)`. `// lint:allow Z00x` at the end of a line silences that one finding.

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
Run: `./app out.png [dark|light] [1-4] [verbose] [phone|tablet|desktop] [p0-p9]` writes one PNG and prints the audit (keywords in any order; a device keyword overrides the app's; `zk.page(ui)` reads p0-p9).

## Layout
| zk | CSS / Tailwind | SwiftUI |
|---|---|---|
| `zk.vstack(ui, gap, pad)` … `zk.close(ui)` | `flex flex-col gap-* p-*` | `VStack` |
| `zk.hstack(ui, gap, pad)` | `flex gap-* p-*` | `HStack` |
| `zk.zstack(ui, pad)` | `relative` + `absolute inset-0` | `ZStack` |
| `zk.grid(ui, zk.Cols.c2, gap)` | `grid grid-cols-2 gap-*` (cells stretch to the row) | `LazyVGrid` |
| `zk.scroll(ui, zk.Axis.vertical)` / `.horizontal` | `overflow-y-auto` (clips; momentum; rubber band) | `ScrollView` |
| `zk.stick_to_bottom(ui)` (right after `scroll`) | chat pinning | `defaultScrollAnchor(.bottom)` |
| `zk.screen(ui)` | `min-h-screen` | root |
| `zk.spacer(ui)` | `flex-1` (empty) | `Spacer()` |
| `zk.fill_w(ui)` / `fill_h` / `fill` | `flex-1` / `w-full` | `.frame(maxWidth: .infinity)` |
| `zk.fixed(ui, zk.Dim.panel, zk.Dim.auto)` | `w-[352px]` | `.frame(width:)` |
| `zk.max_w(ui, zk.Dim.readable)` | `max-w-* mx-auto` (caps, centres) | `.frame(maxWidth:)` |
| `zk.full_width(ui)` | opt out of the automatic cap | — |
| `zk.align(ui, zk.Align.center)` (stretch, start, center, end) | `items-*` | `alignment:` |
| `zk.justify(ui, zk.Justify.between)` (start, center, end, between) | `justify-*` | spacers |
| `zk.pad_xy(ui, zk.Space.sp4, zk.Space.sp2)` | `px-4 py-2` | `.padding(.horizontal)` |
| `zk.key(ui, i)` | `key=` | `ForEach(id:)` |

Sizing: nodes hug their content; `fill` shares free space; stacks stretch across by default, components keep their size. Text wraps to its column (it shrinks to its longest word before a row overflows). Frames snap to device pixels.

### Safe widths (automatic, desktop and tablet; phone is always full width)
| What | Cap (centred) |
|---|---|
| a column / card / glass / section / group straight in `zk.screen` (or in its vertical `zk.scroll`) | `Dim.readable` 560 (~75 characters of body a line) |
| the same, when it is a form (a labelled `text_field`, and no group / list row / section) | `Dim.form` 448 (`max-w-md`) |
| an `hstack`, `zstack` or `grid` straight in the screen | `Dim.wide` 1152 |
| a card / glass / section / group anywhere not already inside a capped column | `Dim.readable` |

`fill`, `fill_w` and stretch never remove a cap (a capped node fills up to its cap). `zk.max_w(ui, d)` picks another cap; `zk.full_width(ui)` removes it (dashboards that really span the window). Sheets are `Dim.sheet` on desktop.

## Tokens
| Family | Values |
|---|---|
| `Space` | `none 0, sp1 4, sp2 8, sp3 12, sp4 16, sp5 20, sp6 24, sp8 32, sp10 40, sp12 48, sp16 64` |
| `Dim` | `auto, d16 d20 d24 d28 d32 d36 d40 d44 d48 d56 d64 d88 d120 d240 d320, panel 352, sidebar 280, sheet 540, form 448, readable 560, wide 1152` |
| `Radius` | `auto` (component's own), `none, sm 6, md 10, lg 14, xl 20, xxl 28, full` |
| `Type` | `large_title 34/40 (hero: a screen's big title, onboarding, empty states), title 26/32, headline 17/24, body 15/20, body_strong 15/20, label 13/16, footnote 13/16, caption 12/16` |
| `Role` | `text, text_secondary, text_tertiary, text_on_accent, accent, success, warning, danger, separator, fill, surface_sunken` |
| `Tone` | `neutral, accent, success, warning, danger` (pills) |
| `Btn` | `primary, secondary, tinted, plain, destructive, glass` |
| `Lines` | `l1 … l6`; `TextAlign`: `start, center, end`; `Axis`: `vertical, horizontal`; `Side`: `me, them`; `Cols`: `c1 … c6` |
| `Art` | `sunset, ocean, forest, grape, ember, mono, dusk` (procedural artwork; `dusk` is the Control Centre's album art) |
| `Hue` | `auto, blue, green, orange, yellow, red, pink, purple, indigo, teal, gray` (tile colours; `auto` = the icon's own: display blue, headphones pink, keyboard gray, trackpad indigo, app marks their app's) |
| `Fit` | `fill, contain, cover` (images; paths: absolute, next to the app, or under `$ZAGKIT_ROOT`; a missing file draws a faint placeholder and logs once) |
| `Elev` / `Motion` / `Glass` | `flat raised floating overlay` / `snappy smooth bouncy gentle` / `regular clear thick` (menus and sheets use a light popover frost by themselves) |
| `Device` | `desktop` (36 pt controls, 28 pt min target, rows 44), `tablet`, `phone` (44 / 44, rows 52) |

## Components
| Call | Returns |
|---|---|
| `zk.text(ui, "Hi", zk.Type.body)` + `zk.color(ui, zk.Role.text_secondary)` | — |
| `zk.truncate(ui)` (one line, ellipsis) · `zk.lines(ui, zk.Lines.l2)` · `zk.text_align(ui, zk.TextAlign.center)` | — |
| `zk.text_pct(ui, 0.62, t)` "62%" · `zk.text_int(ui, 12408, t)` "12,408" · `zk.text_time(ui, 187, t)` "3:07" | — |
| `zk.icon(ui, zk.Icon.moon, zk.Dim.d24)` | — |
| `if (zk.button(ui, "Apply", zk.Btn.primary)) { … }` | clicked |
| `if (zk.icon_button(ui, zk.Icon.plus, "Add", zk.Btn.glass)) { … }` (label = accessible name, required) | clicked |
| `n.on = zk.toggle(ui, "Title", n.on)` · `zk.toggle_row(ui, zk.Icon.moon, "Night Shift", n.on)` | new bool |
| `n.ok = zk.checkbox(ui, "Remember me", n.ok)` | new bool |
| `n.v = zk.slider(ui, n.v)` · `zk.slider_row(ui, "Volume", zk.Icon.speaker, zk.Icon.speaker_hi, n.v)` | new 0..1 |
| `n.i = zk.segmented(ui, "Day\|Week\|Month", n.i)` | new index |
| `n.i = zk.picker(ui, "Small\|Default\|Large", n.i)` (glass menu) · `zk.picker_row(ui, icon, "Text Size", labels, n.i)` | new index |
| `n.k = zk.stepper(ui, n.k, 1, 8)` · `zk.stepper_row(ui, "Guests", n.k, 1, 8)` | new int |
| `let f: zk.Field = zk.text_field(ui, "Email", "you@example.com")` + `zk.secure(ui)` for passwords | handle |
| `zk.search_field(ui, "Search")` · `zk.composer(ui, "Message")` | handle |
| `zk.field_text(ui, f)` (pass it straight to a call) · `zk.field_len` · `zk.submitted(ui, f)` · `zk.field_clear` · `zk.field_set(ui, f, "x")` · `zk.focus(ui, f)` | — |
| `if (zk.list_row(ui, zk.Icon.bell, "Alerts", "Banners", "On")) { … }` (Icon.none / "" to omit) | tapped |
| `zk.nav_row(ui, zk.Icon.wifi, "Wi-Fi", "Home")` · `zk.person_row(ui, "Ada Lovelace", "Hello", "9:41")` | tapped |
| `zk.card(ui)` … `close` (glass, pad 16, gap 12, radius 20) · `zk.glass(ui, zk.Glass.regular)` … `close` (pad 24; in a row it hugs its content at the top, so a footer follows the content; `zk.fill_h` for equal heights) | — |
| `zk.section(ui, "Appearance")` … `close` · `zk.group(ui)` … `close` (platter; rows get hairlines) | — |
| `zk.toolbar(ui)` … `close` (glass capsule for icon buttons) | — |
| `n.open = zk.sheet(ui, n.open)` … `close` (modal glass sheet; tap outside dismisses) | still open |
| `zk.nav_bar(ui, "Settings")` · `if (zk.nav_back(ui, "Ada", "Chats")) {…}` · `zk.nav_subtitle(ui, "Active now")` | back tapped |
| `n.tab = zk.tab_bar(ui, "Home\|Search\|Profile", n.tab)` + `zk.tab_icons(ui, a, b, c, d)` (floating glass, pinned to the bottom; scrolls leave room) | new index |
| `let t: i32 = zk.dock(ui, "Mail\|Music\|Photos\|Chat\|Settings", zk.Icon.mail, zk.Icon.heart, zk.Icon.photo, zk.Icon.chat, zk.Icon.gear)` + `zk.dock_running(ui, 0)` (macOS dock pinned bottom-centre: glass shelf, springy hover magnification, running dots; up to 5 apps, `Icon.none` for unused) | tapped index or -1 |
| `zk.badge(ui, 3)` · `zk.pill(ui, "Live", zk.Tone.success)` · `zk.avatar(ui, "Ada Lovelace", zk.Dim.d40)` | — |
| `zk.progress(ui, s.upload)` · `zk.progress_ring(ui, s.battery, zk.Dim.d40)` · `zk.spinner(ui)` | — |
| `zk.artwork(ui, zk.Art.grape, zk.Dim.d240, zk.Radius.xl)` | — |
| `zk.image(ui, "assets/photo.png", zk.Dim.d240, zk.Dim.auto, zk.Fit.cover, zk.Radius.lg)` (PNG or SVG; `Fit`: `fill contain cover`; give one size and the other follows the aspect) | — |
| `zk.avatar_img(ui, "assets/ada.png", zk.Dim.d40)` · `zk.icon_img(ui, "assets/logo.svg", zk.Dim.d24, zk.Role.text)` (tinted) | — |
| `zk.bubble(ui, "text", zk.Side.me)` · `zk.typing_dots(ui)` | — |
| `zk.divider(ui)` · `n.i = zk.appearance(ui, n.i)` (applies Light/Dark/Auto and returns the index that agrees with the host: bind the segmented control to it) | — |
| `zk.window(ui)` … `close` (desktop window: glass, pad sp6, gap sp6, traffic lights first; add `zk.full_width(ui)` beside a panel) | — |
| `zk.heading(ui, "Control Centre", "Display, devices and media")` (title over a secondary subtitle; "" for none) | — |
| `zk.section_detail(ui, "Devices", "4 connected")` … `close` (a section whose label row has a trailing detail) | — |
| `n.media = zk.now_playing(ui, zk.Art.dusk, "Title", "Artist", n.media)` (art, eyebrow, title, artist, transport, scrubber; state `zk.Media{ .elapsed = 102, .total = 248, .playing = true }`) | edited Media |
| `n.playing = zk.transport(ui, n.playing)` · `n.at = zk.scrubber(ui, n.at, n.total)` (the media card's parts) | new value |
| `zk.tint(ui, zk.Hue.pink)` after a `list_row` / `nav_row` / `picker_row` (its tile colour) · `zk.dock_tints(ui, a, b, c, d, e)` after `zk.dock` | — |

Icons: `sun_lo sun_hi speaker speaker_hi moon tone check play pause back forward display headphones keyboard trackpad chevron chevron_left chevron_down updown plus minus xmark search person gear bell chat home mail lock photo heart arrow_up ellipsis wifi bluetooth clock trash star bolt`, and the dock's app marks `app_files app_music app_notes app_settings app_messages` (`none` = no icon).

## Ten screens (compiled and audited in demo/zk_examples.zag)
Each is a view function; `main` is the skeleton's. `zk_examples out.png dark 2 phone p0..p9` renders them.

State used by all ten:
```zag
struct App {
    wifi: bool,
    bluetooth: bool,
    text_size: i32,
    bold: bool,
    signed_in: bool,
    page: i32,
    remember: bool,
    playing: bool,
    position: f64,
    volume: f64,
    liked: bool,
    step: i32,
    tab: i32,
    filter: i32,
    sheet: bool,
    guests: i32,
    notify: bool,
    storage: f64,   // data values live in state: a raw 0.72 in a view is Z001
}
```

### 1. Settings (p0)
```zag
fn settings(ui: @borrows_mut *zk.Ui, s: App) App {
    let n: App = s;
    zk.screen(ui);
        zk.nav_bar(ui, "Settings");
        zk.scroll(ui, zk.Axis.vertical);
            zk.vstack(ui, zk.Space.sp6, zk.Space.sp4);
                zk.hstack(ui, zk.Space.sp4, zk.Space.none);
                zk.align(ui, zk.Align.center);
                    zk.avatar(ui, "Micah Cooley", zk.Dim.d64);
                    zk.vstack(ui, zk.Space.sp1, zk.Space.none);
                        zk.text(ui, "Micah Cooley", zk.Type.headline);
                        zk.text(ui, "Account, iCloud and more", zk.Type.footnote);
                    zk.close(ui);
                zk.close(ui);
                zk.section(ui, "Connectivity");
                    zk.group(ui);
                        n.wifi = zk.toggle_row(ui, zk.Icon.wifi, "Wi-Fi", n.wifi);
                        n.bluetooth = zk.toggle_row(ui, zk.Icon.bluetooth, "Bluetooth", n.bluetooth);
                        if (zk.nav_row(ui, zk.Icon.bell, "Notifications", "On")) { n.page = 1; }
                    zk.close(ui);
                zk.close(ui);
                zk.section(ui, "Display");
                    zk.group(ui);
                        n.text_size = zk.picker_row(ui, zk.Icon.gear, "Text Size", "Small|Default|Large", n.text_size);
                        n.bold = zk.toggle_row(ui, zk.Icon.bolt, "Bold Text", n.bold);
                    zk.close(ui);
                zk.close(ui);
                if (zk.button(ui, "Sign Out", zk.Btn.destructive)) { n.signed_in = false; }
            zk.close(ui);
        zk.close(ui);
    zk.close(ui);
    return n;
}```

### 2. List -> detail (p1)
```zag
fn list(ui: @borrows_mut *zk.Ui, s: App) App {
    let n: App = s;
    zk.screen(ui);
        zk.nav_bar(ui, "Inbox");
        zk.scroll(ui, zk.Axis.vertical);
            zk.vstack(ui, zk.Space.sp4, zk.Space.sp4);
                zk.group(ui);
                    if (zk.person_row(ui, "Ada Lovelace", "Notes on the analytical engine", "9:41")) { n.page = 1; }
                    if (zk.person_row(ui, "Grace Hopper", "Found the bug. It was a moth.", "8:15")) { n.page = 2; }
                    if (zk.person_row(ui, "Alan Turing", "Can machines think? A proposal", "Mon")) { n.page = 3; }
                    if (zk.person_row(ui, "Katherine Johnson", "Trajectory numbers attached", "Sun")) { n.page = 4; }
                zk.close(ui);
            zk.close(ui);
        zk.close(ui);
    zk.close(ui);
    return n;
}```

### 3. Login (p2)
```zag
fn login(ui: @borrows_mut *zk.Ui, s: App) App {
    let n: App = s;
    zk.screen(ui);
        zk.vstack(ui, zk.Space.sp6, zk.Space.sp6);
        zk.fill(ui);
        zk.justify(ui, zk.Justify.center);
            zk.vstack(ui, zk.Space.sp2, zk.Space.none);
                zk.text(ui, "Welcome back", zk.Type.large_title);
                zk.text(ui, "Sign in to continue to your library.", zk.Type.body);
                zk.color(ui, zk.Role.text_secondary);
            zk.close(ui);
            zk.card(ui);
                let _email: zk.Field = zk.text_field(ui, "Email", "you@example.com");
                let pw: zk.Field = zk.text_field(ui, "Password", "Required");
                zk.secure(ui);
                n.remember = zk.checkbox(ui, "Remember me", n.remember);
                if (zk.button(ui, "Sign In", zk.Btn.primary) || zk.submitted(ui, pw)) { n.signed_in = true; }
                zk.fill_w(ui);
            zk.close(ui);
            if (zk.button(ui, "Forgot password?", zk.Btn.plain)) { n.page = 1; }
        zk.close(ui);
    zk.close(ui);
    return n;
}```

### 4. Chat (p3)
```zag
fn chat(ui: @borrows_mut *zk.Ui, s: App) App {
    let n: App = s;
    zk.screen(ui);
        let _back: bool = zk.nav_back(ui, "Ada Lovelace", "Chats");
        zk.nav_subtitle(ui, "Active now");
        zk.scroll(ui, zk.Axis.vertical);
        zk.stick_to_bottom(ui);
            zk.vstack(ui, zk.Space.sp2, zk.Space.sp4);
                zk.bubble(ui, "Are we still on for Thursday?", zk.Side.them);
                zk.bubble(ui, "Yes! I booked the table for seven.", zk.Side.me);
                zk.bubble(ui, "Perfect. I will bring the notes on the engine.", zk.Side.them);
                zk.typing_dots(ui);
            zk.close(ui);
        zk.close(ui);
        zk.vstack(ui, zk.Space.none, zk.Space.sp4);
            let box: zk.Field = zk.composer(ui, "Message");
            if (zk.submitted(ui, box)) { zk.field_clear(ui, box); }
        zk.close(ui);
    zk.close(ui);
    return n;
}```

### 5. Dashboard card grid (p4)
```zag
fn stat(ui: @borrows_mut *zk.Ui, label: @borrows []u8, value: i64, trend: @borrows []u8, t: zk.Tone) void {
    zk.card(ui);
        zk.text(ui, label, zk.Type.footnote);
        zk.text_int(ui, value, zk.Type.title);
        zk.pill(ui, trend, t);
    zk.close(ui);
}
fn dashboard(ui: @borrows_mut *zk.Ui, s: App) App {
    let n: App = s;
    zk.screen(ui);
        zk.nav_bar(ui, "Overview");
        zk.scroll(ui, zk.Axis.vertical);
            zk.vstack(ui, zk.Space.sp4, zk.Space.sp4);
                n.filter = zk.segmented(ui, "Day|Week|Month", n.filter);
                zk.grid(ui, zk.Cols.c2, zk.Space.sp4);
                    stat(ui, "Visitors", 12408, "+12%", zk.Tone.success);
                    stat(ui, "Orders", 1204, "+3%", zk.Tone.success);
                    stat(ui, "Refunds", 18, "+2", zk.Tone.warning);
                    stat(ui, "Errors", 3, "-40%", zk.Tone.accent);
                zk.close(ui);
                zk.card(ui);
                    zk.text(ui, "Storage", zk.Type.headline);
                    zk.progress(ui, n.storage);
                    zk.text(ui, "72% of 2 TB used", zk.Type.footnote);
                zk.close(ui);
            zk.close(ui);
        zk.close(ui);
    zk.close(ui);
    return n;
}```

### 6. Media player (p5)
```zag
fn player(ui: @borrows_mut *zk.Ui, s: App) App {
    let n: App = s;
    zk.screen(ui);
        zk.vstack(ui, zk.Space.sp6, zk.Space.sp6);
        zk.fill(ui);
        zk.align(ui, zk.Align.center);
        zk.justify(ui, zk.Justify.center);
            zk.artwork(ui, zk.Art.grape, zk.Dim.d240, zk.Radius.xl);
            zk.vstack(ui, zk.Space.sp1, zk.Space.none);
            zk.align(ui, zk.Align.center);
                zk.text(ui, "Midnight City", zk.Type.title);
                zk.text(ui, "M83 - Hurry Up, We're Dreaming", zk.Type.body);
                zk.color(ui, zk.Role.text_secondary);
            zk.close(ui);
            zk.vstack(ui, zk.Space.sp1, zk.Space.none);
            zk.fill_w(ui);
                n.position = zk.slider(ui, n.position);
                zk.hstack(ui, zk.Space.none, zk.Space.none);
                    zk.text_time(ui, 74, zk.Type.caption);
                    zk.spacer(ui);
                    zk.text_time(ui, 243, zk.Type.caption);
                zk.close(ui);
            zk.close(ui);
            zk.hstack(ui, zk.Space.sp6, zk.Space.none);
            zk.align(ui, zk.Align.center);
                let _p: bool = zk.icon_button(ui, zk.Icon.back, "Previous", zk.Btn.plain);
                if (zk.icon_button(ui, zk.Icon.pause, "Pause", zk.Btn.glass)) { n.playing = !n.playing; }
                let _f: bool = zk.icon_button(ui, zk.Icon.forward, "Next", zk.Btn.plain);
            zk.close(ui);
            n.volume = zk.slider_row(ui, "Volume", zk.Icon.speaker, zk.Icon.speaker_hi, n.volume);
        zk.close(ui);
    zk.close(ui);
    return n;
}```

### 7. Onboarding (p6)
```zag
fn onboarding(ui: @borrows_mut *zk.Ui, s: App) App {
    let n: App = s;
    zk.screen(ui);
        zk.vstack(ui, zk.Space.sp6, zk.Space.sp8);
        zk.fill(ui);
        zk.align(ui, zk.Align.center);
            zk.spacer(ui);
            zk.artwork(ui, zk.Art.ocean, zk.Dim.d120, zk.Radius.xxl);
            zk.text(ui, "Your music, everywhere", zk.Type.large_title);
            zk.text_align(ui, zk.TextAlign.center);
            zk.text(ui, "Pick up where you left off on every device. Downloads stay in sync and play offline.", zk.Type.body);
            zk.text_align(ui, zk.TextAlign.center);
            zk.color(ui, zk.Role.text_secondary);
            zk.spacer(ui);
            zk.progress(ui, ((n.step + 1) as f64) / (3 as f64));
            if (zk.button(ui, "Continue", zk.Btn.primary)) { n.step = n.step + 1; }
            zk.fill_w(ui);
            if (zk.button(ui, "Skip", zk.Btn.plain)) { n.step = 3; }
        zk.close(ui);
    zk.close(ui);
    return n;
}```

### 8. Profile (p7)
```zag
fn profile(ui: @borrows_mut *zk.Ui, s: App) App {
    let n: App = s;
    zk.screen(ui);
        zk.nav_bar(ui, "Profile");
        zk.scroll(ui, zk.Axis.vertical);
            zk.vstack(ui, zk.Space.sp6, zk.Space.sp4);
                zk.vstack(ui, zk.Space.sp2, zk.Space.none);
                zk.align(ui, zk.Align.center);
                    zk.avatar(ui, "Grace Hopper", zk.Dim.d88);
                    zk.text(ui, "Grace Hopper", zk.Type.title);
                    zk.pill(ui, "Rear Admiral", zk.Tone.accent);
                zk.close(ui);
                zk.hstack(ui, zk.Space.sp3, zk.Space.none);
                    if (zk.button(ui, "Message", zk.Btn.primary)) { n.page = 3; }
                    zk.fill_w(ui);
                    if (zk.button(ui, "Follow", zk.Btn.tinted)) { n.liked = !n.liked; }
                    zk.fill_w(ui);
                zk.close(ui);
                zk.card(ui);
                    zk.text(ui, "About", zk.Type.headline);
                    zk.text(ui, "Computer scientist and pioneer of programming languages. Wrote the first compiler and popularised the word bug.", zk.Type.body);
                zk.close(ui);
                zk.group(ui);
                    let _a: bool = zk.nav_row(ui, zk.Icon.photo, "Photos", "128");
                    let _b: bool = zk.nav_row(ui, zk.Icon.star, "Favourites", "12");
                zk.close(ui);
            zk.close(ui);
        zk.close(ui);
        n.tab = zk.tab_bar(ui, "Home|Search|Profile", n.tab);
        zk.tab_icons(ui, zk.Icon.home, zk.Icon.search, zk.Icon.person, zk.Icon.none);
    zk.close(ui);
    return n;
}```

### 9. Search with results (p8)
```zag
fn search(ui: @borrows_mut *zk.Ui, s: App) App {
    let n: App = s;
    zk.screen(ui);
        zk.vstack(ui, zk.Space.sp3, zk.Space.sp4);
            zk.text(ui, "Search", zk.Type.large_title);
            let q: zk.Field = zk.search_field(ui, "Artists, songs, podcasts");
            if (zk.submitted(ui, q)) { n.page = 1; }
            n.filter = zk.segmented(ui, "All|Songs|Artists", n.filter);
        zk.close(ui);
        zk.scroll(ui, zk.Axis.vertical);
            zk.vstack(ui, zk.Space.sp4, zk.Space.sp4);
                zk.section(ui, "Top results");
                    zk.group(ui);
                        let _a: bool = zk.list_row(ui, zk.Icon.star, "Midnight City", "Song - M83", "4:03");
                        let _b: bool = zk.list_row(ui, zk.Icon.person, "M83", "Artist", "");
                        let _c: bool = zk.list_row(ui, zk.Icon.photo, "Hurry Up, We're Dreaming", "Album - 2011", "");
                    zk.close(ui);
                zk.close(ui);
            zk.close(ui);
        zk.close(ui);
    zk.close(ui);
    return n;
}```

### 10. Modal sheet (p9)
```zag
fn modal(ui: @borrows_mut *zk.Ui, s: App) App {
    let n: App = s;
    zk.screen(ui);
        zk.nav_bar(ui, "Trips");
        zk.vstack(ui, zk.Space.sp4, zk.Space.sp4);
            zk.card(ui);
                zk.text(ui, "Lisbon", zk.Type.headline);
                zk.text(ui, "12 - 16 May, 2 guests", zk.Type.footnote);
                if (zk.button(ui, "Edit booking", zk.Btn.tinted)) { n.sheet = true; }
            zk.close(ui);
        zk.close(ui);
        n.sheet = zk.sheet(ui, n.sheet);
            zk.text(ui, "Edit booking", zk.Type.title);
            zk.group(ui);
                n.guests = zk.stepper_row(ui, "Guests", n.guests, 1, 6);
                n.notify = zk.toggle_row(ui, zk.Icon.bell, "Price alerts", n.notify);
            zk.close(ui);
            zk.hstack(ui, zk.Space.sp3, zk.Space.none);
                if (zk.button(ui, "Cancel", zk.Btn.secondary)) { n.sheet = false; }
                zk.fill_w(ui);
                if (zk.button(ui, "Save", zk.Btn.primary)) { n.sheet = false; }
                zk.fill_w(ui);
            zk.close(ui);
        zk.close(ui);
    zk.close(ui);
    return n;
}```

## Audit messages (fix from the message)
```
AUDIT unclosed  screen>vstack: 1 stack(s) never closed -> add zk.close(ui) after its last child
AUDIT overflow  screen>hstack: children overflow by 52.4pt -> remove a zk.fixed inside it, use a smaller Space step, or let it hug
AUDIT overflow  ...>text "Supercalifragilistic": text overflows by 12.0pt (a word longer than its column) -> add zk.truncate(ui) after it, or give it room
AUDIT target    screen>button "Go": 48.0x20.0pt < 28.0pt target for this Device -> remove zk.fixed on it, or give it a larger Dim
AUDIT key       screen>toggle_row[1] "Item": shares its id with an earlier widget -> call zk.key(ui, i) first in the loop body
AUDIT a11y      ...>icon_button: icon_button with an empty label -> pass a name: zk.icon_button(ui, zk.Icon.xmark, "Close", ...)
AUDIT contrast  ...>text "...": 3.9:1 on its backdrop < 4.5:1 even at full ink -> put it on a zk.card / zk.glass surface, or move it off the bright part of the backdrop
AUDIT measure   ...>text "Body text ...": lines run ~92 characters (> 75) -> keep it in a readable column: add zk.max_w(ui, zk.Dim.readable) on its container (or drop zk.full_width)
```
Legibility needs nothing from you: zk measures every run (text, button labels, pill labels) on the composited frame and, only where the backdrop drops it under its bar, steps that run's ink up (secondary to primary tier, then full strength; links and tones keep their hue). Only if that is still short, at rest in the dark theme, does light ink get a soft shadow the shape of its own glyphs (2 pt, like a web text-shadow); never a scrim, band or box behind the words, and never during the light/dark morph. Text under a tab bar, a menu or a modal sheet is not audited.

## Compiler gotchas (znc, today)
1. Struct literals: set every field (`State{ .a = 0, .b = false }`).
2. Write tokens (`zk.Space.sp3`), never numbers; the lint catches the rest.
3. No closures, no generics: views are plain functions `fn view(ui, s) S`; loops are `while`.
4. An empty `{ }` function body is dropped; `as` and `switch` are reserved words; never re-declare a parameter's name.
5. Negative literals are written `0 - 1`; never keep `zk.field_text(...)` in a `let` (pass it straight into a call).
