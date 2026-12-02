# W6 design review: Control Centre demo

Reviewer stance: senior product designer, bar = macOS Tahoe Control Center / Liquid Glass, visionOS, Linear, Raycast, Vercel. Judged from the 2x still (`out/review/rv/before.png`, commit 506c5e3) and the 240-frame tour (frames 0-239, step 1), at full size and at 2-3x crops.

## Ranked defects (before), most visible first

1. **The Display panel reads as a pink plastic slab.** It transmits the wallpaper's hot magenta almost unfiltered, so the largest surface in the picture is the loudest colour. Against it the system-blue accent (Apply, slider fill, switch) clashes hue-on-hue, white text sits at about 4:1, and the indigo window beside it looks like it belongs to a different product. Dark Control Center glass is smoky and near-neutral, with only a hint of the wallpaper.
2. **Grey smudge down the panel's left side.** The panel crossed the window's edge by 32 pt. Through the lens, that strip of dark window plus its hairline came out as a grey vertical band with a hard inner edge, about 50 pt wide. It looks like a rendering error, not depth.
3. **The glass edge looks thick and glossy.** A 16 pt bevel with a broad pale band along the top and a grey band down the left reads as a moulded plastic frame. Liquid Glass has a hairline specular rim and a narrow lens.
4. **Icons look hand-assembled.** Transport "skip" glyphs are four capsules each, so they read as `«` `»` chevrons rather than skip triangles. The headphones are five sticks, the keyboard is a blob, the trackpad is an empty square, Settings is a ring that looks like a record button, and the Messages tail is a stick. At icon size, primitives meeting at points show joints and blobs.
5. **Composition is unbalanced.** The panel is 86 pt shorter than the window and ends in mid-air, the right margin (24 pt) does not match the left (40 pt), and nothing aligns to the window's bottom edge. There is a dead band of wallpaper under the panel.
6. **Dated chrome details.** There are 1 px "sheen" lines across the top of the window, the Now Playing card, the device group, every device tile and every dock tile. The Apply button is a gel button: a strong gradient, a specular line along its top and a coloured glow underneath. Each of these is a 2010-era tell.
7. **The segmented thumb looks like candy.** It is a glossy pink lens with a white wash and a bright top sheen, a boiled sweet on a pink track. The motion is good, but the material is too much.
8. **Heavy shadows.** The panel's drop (18 pt, alpha 0.46, 48 pt radius) and the window's (20 pt, 0.52) are darker and longer than Tahoe's. The bottom of the panel looks weighted.
9. **The toggle's colour cross-fade turns muddy.** It is a linear fade over the knob's whole flight, so for about 100 ms the track is half blue over a pinkish translucent track: lavender (frames 84-88).
10. **Now Playing artwork and scrubber.** The art is two overlapping circles on a gradient, which reads as clip art. The scrubber is a 4 pt meter bar with no play head.
11. **No slider affordances.** Brightness is a bare track. Control Center brackets its sliders with a small and a large glyph, and Sound is missing entirely, although it is the most-used Control Center slider.
12. **Dock magnification of 1.32x is a little cartoonish.** macOS default-ish is about 1.25x. The motion itself (springs, gaussian falloff) is good.
13. **A stray pointer dot sits in the still.** Frame 0 of the script parks the cursor on the wallpaper left of the dock, so every still has an unexplained white dot.
14. **Panel blur is capped at 18 pt.** Anything above overflowed the GPU staging (`BG_PX` 700x520 pt in the hosts), which forced either a weak frost (colour blotches through text) or a silent CPU fallback.
15. **No light appearance.** The material has a legibility switch, but nothing in the demo showed it.

Smaller notes: the section label "Appearance" plus the title plus the subtitle make three header tiers before the first control. The chevrons are a touch heavy. The dock shelf's top rim is a bright tube.

## Fixes made (this pass)

Images: `out/review/rv/before.png` (raw) and `before_c.png` (compressed); `after.png`, `after_light.png` and `contact.png`, a motion contact sheet with five rows: dock sweep 8/20/32/46, segmented flight 158-176, Night Shift 78-90, brightness drag 100-130, Apply press 194-214.

1. **Panel colour (defect 1).** The glass is now smoky dark: vib 0.74, gain 0.52, adapt 0.15 (no milky lift, which is what read as frosted plastic), legibility 1 and blur 24 pt. The wallpaper light behind the panel moved from hot magenta to orchid, so the panel sits between the indigo and the blue accent. White text on the panel is now well above 4.5:1.
2. **Window strip (defect 2).** The panel no longer overlaps the window. The window is 648 wide, the gap is 20 and the panel is 352, so both outer margins are 40 pt.
3. **Glass edge (defect 3).** The bevel went from 16 to 8 pt and thickness to 9, with refl 0.08, glow 0.05 and rim 0.18, so the edge reads as a hairline rather than a frame. This is partly fixed; see remaining item 1.
4. **Icons (defect 4).** New `ui/icons.zag` is a pure-Zag vector icon rasterizer: paths with cubic curves, arcs, round-capped strokes and rounded triangles; nonzero fill with exact span coverage and 16 sub-rows; shapes combine by union and cut. It bakes 15 small icons and 5 dock marks at 11 sizes into a `text.Atlas` (GPU slot 7, owned by `ui/type.zag`), so icons draw through the glyph path on both CPU and GPU at no per-frame cost. Every icon was replaced: transport (real skip triangles, pause), the four devices, the slider glyphs (sun small and large, speaker and speaker with waves), the toggle glyphs (moon, half-circle), and the dock (folder, beamed notes, ruled page, eight-tooth gear, bubble with a curved tail). `kit/svg.zag` was not usable: it depends on kit-internal modules and produces RGBA images, and this stack has no image primitive.
5. **Composition (defect 5).** The panel shares the window's title baseline and its bottom edge (78 to 600). A Sound slider fills the panel honestly instead of padding it.
6. **Dated chrome (defect 6).** Removed the sheen lines on the window, card, group, device tiles and dock tiles. The button is flat (a 6% gradient), with no top specular and no resting glow.
7. **Segmented thumb (defect 7).** Rim 0.32, glow 0.05, vib 1.0, no top sheen and a flat white 0.20 wash. The track is now the same faint platter as the switch group, so the panel has one container language.
8. **Shadows (defect 8).** Panel dy 12 / amb_r 40 / amb_a 0.40 / con_a 0.55x. Window dy 18 / 56 / 0.46. Dock dy 8 / 28 / 0.30. Knob shadows 0.18.
9. **Toggle fade (defect 9).** The colour now follows `smoothstep(0.22, 0.78, knob)`, and the off-track fades under the blue. On the frames, the track is grey or blue for all but about one frame (86).
10. **Artwork and scrubber (defect 10).** The artwork is now a dusk scene (sun on a horizon). The scrubber is a 3 pt track with a 9 pt play-head knob.
11. **Slider affordances (defect 11).** Both sliders have small and large glyphs on the track line (`slider_row` takes an `inset`).
12. **Dock (defect 12).** Magnification is 1.25x (`icons.DOCK_MAX_K`), the spring damping is 30, and the shelf is lighter (bevel 9, rim 0.20).
13. **Stray pointer (defect 13).** The script's pointer now enters from below the canvas, so the still has no stray dot.
14. **Blur cap (defect 14).** The GPU staging is sized by `centre.stage_bg_px` / `stage_out_px` (620x780 and 560x560 pt), which both hosts use. Blur 24 runs on the GPU (`cpu_frames=0`).
15. **Light appearance (defect 15).** `zagapp light <png>` renders it. `ui.palette_light()` adds `Pal.light`, `ink` and `ink_a`; widgets draw translucent chrome in `ink`; `window_direct` takes `light`. The light panel uses legibility 0, vib 1.15 and a milky white 0.62 veil. The appearance control starts on "Light".

## Remaining (ranked)

1. **The glass bevel is still a soft, slightly grey band** about 8 pt wide on every side. The lens pulls in brighter, unfiltered wallpaper from outside the panel, and that band skips the face's vibrancy and legibility treatment. Fixing it belongs in `render/glass.zag`: apply legibility and vibrancy to the refracted bevel samples consistently, or lower the lens gain at the outline. I left it alone because it is not clearly a bug.
2. **Material mismatch:** the window is an opaque near-black slab next to a glass panel. A Tahoe window would be glass too, at least a translucent sidebar or toolbar. This needs a cheap big-surface blur first (a half-resolution blur pass).
3. **The Apply button is still the heaviest element:** a full-width saturated bar. Consider a tinted-glass button, or a compact trailing button.
4. **The artwork is still primitive geometry.** It wants a real image (PNG decode into an image primitive) or a richer generative scene.
5. **The toggle colour still blends in linear RGB** for about one frame. The proper fix is an OKLab mix of track colours (a small helper in `ui/anim.zag`).
6. **The Appearance control does not switch the palette live.** Picking Light should cross-fade the theme, which needs the window to rebake and both palettes to be interpolated.
7. **Light appearance:** the wallpaper stays dark, the light panel's edge has little rim definition, and secondary text on the milky glass is about 4.5:1.
8. **Header tiers:** the Display title, subtitle and "Appearance" label are three tiers before the first control. Dropping the subtitle or the section label would tighten the panel.
9. **The dock shelf's top rim still reads as a bright tube,** and the tile shadows could be tighter.
10. **Large-blur cost:** blur 24 on a 352x522 panel at 2x is fine offline, but a live 120 Hz drag would benefit from a half-resolution blur.

## Log
- 2026-12-02 step 1 (gates w4/w3 pass): no window overlap and balanced margins, panel bottom-aligned to the window; smoky dark glass (vib 0.74, gain 0.52, adapt 0.15, legibility 1, blur 24) and orchid wallpaper behind it; vector icon atlas (ui/icons.zag, slot 7) for transport, devices, slider and toggle glyphs, and the dock; sheens and the gel button removed; calmer segmented thumb; sharpened toggle fade; dock 1.25x; lighter shadows; GPU staging sized by centre.stage_*_px; light appearance (`zagapp light`).
- 2026-12-02 step 2 (all gates pass, build_host builds): thinner glass edge (bevel 8, refl 0.08, glow 0.05), unified segmented track and platter, light ink 0.78, contact sheet; after.png / after_light.png saved.

## Glass loop 2
- 2026-12-02 bevel band (w4/w3 gates pass, lab CPU/GPU unchanged): the milky band was the key Blinn-Phong lobe (rough 0.3, exponent 20) peaking mid-bevel at 0.16 linear grey, 8x the dark transmission; both specular lobes are now capped at their flat-face value (glass.zag/.metal/.comp), so the face keeps its gloss and the bevel reads as rim + darker lens. out/review/g3/s1_cz.png vs before_cz.png.

## Design loop 2
Images: `out/review/d2/after.png`, `after_light.png`, `contact.png` (tour 20/48/84/120, Light tap 150-162, Apply 176-214, Auto 228-234, rest 270), `contact_theme.png` (morph frames 150-161 and 226-238), `toggle.png` (Night Shift frames 76-88).
- 2026-12-02 (gates pass) Apply rebalanced: a footer with a hairline, a status line ("Applies to 2 displays" / "Saved to 2 displays") and a compact 108x34 capsule (`ui.pill_button`); the "Applied" state eases from blue to green in OKLab on a spring and shows a check.
- 2026-12-02 (gates pass) OKLab: `anim.mix_oklab`; the toggle track is now one fill mixed ink->accent in OKLab with the alpha leading the colour (no stacked grey-under-blue), so the midpoint frames are a clean pale blue, not lavender.
- 2026-12-02 (gates pass) Live theme switching: Light/Dark/Auto drives `App.theme` on a critically damped spring (Auto = dark). `ui.palette_mix` mixes every palette colour in OKLab, with text crossing on smoothstep(0.32, 0.68) so labels dip for only about 2 frames. Window, card, group and glass parameters lerp with it. The hosts re-bake the static layer on the GPU on each frame of the morph (`centre.bake`, 34 bakes per switch, none when idle). The light wallpaper is a pastel aurora whose additive lights cross-fade exactly against the dark set. The light panel and dock use the glass agent's `milk` (0.70 / 0.55) instead of a painted white veil, and light tracks and knobs are firmer.
- 2026-12-02 (gates pass) Header: removed the panel subtitle (two tiers: title, then section label); sections now step on 32 pt.
- 2026-12-02 (gates pass) Dock: bevel 5, thickness 7, refl 0.05, glow 0.02, rim 0.12, so the top edge is a hairline rather than a tube.
- 2026-12-02 (gates pass) Artwork: a dusk lake scene. Eased violet-to-peach sky, stars, an additive sun halo inside the tile, two ridges of domed hills, a broken sun reflection and hash grain, all drawn with primitives that stay inside the tile.
- Not done: the glass window (task 7), because no half-res blur has landed in gpu.zag/hdr.zag yet.
- 2026-12-02 reduced-resolution blur (w5_ab: CPU vs GPU 0 at radius 6/16/40; vs the exact Gaussian 3e-4 / 14e-4 in the interior): sigma >= 6 px runs box-down by 2, sigma >= 12 px by 4, Gaussian with variance-matched sigma, bilinear up (hdr.fb_blur, blur.metal modes 2/3, gpu.zag sess_blur + blur_region_on_gpu). Snapshot reach cut from 8 to 4 sigma (glass.snap_reach). Per panel at 2x (lab, 10 stacked, resolve only): Display-size blur 18/24/40 = 3.3/4.6/9.4 ms -> 1.2/1.3/1.5 ms; a 1200x780 pt window at blur 24/40 = 15.9/27.5 ms -> 5.2/5.6 ms (of which ~3.5 ms is the material + shadow at 3.7 Mpx, not the blur).
- 2026-12-02 light glass (lab milk/milkl CPU vs GPU pass): `Glass.milk` 0..1 (muted backdrop + cool white veil that thins over the lens, rim/spec on top) and `glass.glass_light()` preset; the light-backdrop dark ring now only ramps in over bright backdrops (lum 0.50-0.92), so it no longer reads as a drawn line over mid-grey. Lab: out/review/g3/lab/milk.png, milkl.png.

## Design loop 3
Images: `out/review/d3/after.png`, `after_light.png`, `contact_theme.png` (morph frames 153-164 and 232-246), `before.png` / `before_light.png`.
- 2026-12-02 (gates pass) Light contrast: text alpha blends in linear light, so near-black at a tier alpha over white read ~2:1 (scrubber times 1.76:1). `ui.ta(p, a)` pulls tiers toward opaque in light (0.70 -> 0.93, 0.56 -> 0.89) with a darker light `dim` (0.255); `ui.ia(p, a)` gives chrome (separators, chevrons, scrubber track, footer hairline, segmented track) its gamma-equivalent alpha on light. Light secondary/tertiary now 5.3-7.1:1; dark tertiary 0.52 -> 0.56 (>= 4.7:1 on the glass window).
- 2026-12-02 (gates pass) Mid-morph staging: text flips almost at once (smoothstep c +- 0.015) at its own surface's contrast midpoint (`ui.palette_mix_c`, window 0.38, panel 0.24), every tier is promoted to full-strength primary near the flip (`Pal.tb`), and surfaces pass the mid-tones on an S-curve (slope 2.6). Worst frame on the 30 fps tour: primary 1.26:1 -> 4.16:1, secondary 1.11:1 -> 3.73:1 (one panel frame); window text >= 4.42:1 throughout.
- 2026-12-02 (gates pass) Glass window: the app window is frosted glass (blur 24, smoky legibility 1 in dark, milk 0.82 in light), recorded into the static bake as one glass command, so idle frames cost nothing (tour resolve 6787 ms vs 6737 ms with the solid window; only the 30 morph re-bakes pay). Inner cards thinned to glass layers. Staging 800x800 / 680x600 pt (`centre.stage_*_px`); w5_bake now opens with those sizes. Switch: `centre.GLASS_WINDOW()`.
- 2026-12-02 (gates pass) Light polish: window/panel/dock/tile shadows lighter in light (the grey smudge under the window and the grey dock face came from the window shadow seen through the dock); dock milk 0.66; sky and rose lights on the left of the light wallpaper; unselected segment labels 0.74 (4:1 -> 5+:1).
- Remaining: one panel frame at ~3.7:1 secondary mid-morph at 30 fps (the frame step straddles the midpoint; at 120 Hz the steps are 4x finer); the light panel bevel still shows a faint grey double edge at the bottom (material); the dark glass window's inner group is a cooler grey than the indigo frost.

## Polish loop 4
Images: `out/review/d4/before.png` / `before_light.png`, `after.png` / `after_light.png`, tour frames `out/review/d4/fr/` (0-300, step 1).
- 2026-12-02 (gates pass) Light panel bevel: the grey double edge at the bottom was the light-backdrop dark ring (lring, ~4 px in) sitting between the bright rim and the drop shadow below. The ring now fades on edges turned away from the key light (x(1 - 0.85 smoothstep(0.15, 0.80, -facing)), glass.zag/.metal/.comp); top and left keep highlight-then-shade. Light panel bottom trough 206 -> 230 (face 234). Lab milk/milkl/light CPU vs GPU unchanged (244/252/649 -> 250/252/625e-4); dark glass untouched (ring needs lum > 0.5).
- 2026-12-02 (gates pass) w5_bake worst 92 -> 23e-4 (pixels over 20e-4: 33570 -> 2): the CPU window path drew its shadow before the snapshot, so the CPU frost blurred its own shadow into a darker 20 px rim; it now uses glass.paint_shadowed (the GPU's order). The residual 23e-4 is a few AA pixels on the artwork's hills (approximate sqrt), documented in the test, which now prints the worst pixel's location.
- 2026-12-02 (gates pass) Apply colour: `anim.mix_oklab_via_neutral` dips chroma by 0.85 at the midpoint, so blue <-> green fades through a soft slate instead of a teal "Apply" (return frames 235-243: saturation 0.34 -> 0.08 -> 0.88, no teal).
- 2026-12-02 (gates pass) Dark device group: fill is a lifted indigo of the frost's own hue (0.175, 0.162, 0.285) on the glass window instead of slate (0.150, 0.145, 0.190); group hue 239 sat 0.16 -> 244 sat ~0.21, matching the frost (244, 0.27).
- 2026-12-02 (gates pass) 2x crop pass: the light segmented thumb's shadow made a grey crescent on the pale track (0.22 / 8 pt -> 0.09 / 5 pt in light; crescent 189 -> 208 on a 219 track); the artwork's shadow on the pale rose card was a grey halo (0.20 -> 0.11 in light).
