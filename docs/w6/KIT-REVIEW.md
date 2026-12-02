# Kit stack design review (W6 item 8)

Before/after gallery PNGs: `out/review/kit/before/`, `out/review/kit/after/`.

## Log
- 2026-12-02: elevation reads: two-layer shadows (key + ambient with negative spread), surface lift by elevation (dark: toward white; light: toward pure white), lit top edge on dark raised surfaces, presets retuned (elevated/sheet now s2 + lift). Shadow Bayer dither cut from +-8 to +-1 alpha level (screen-door texture on light surfaces gone). AA corner rings in stroke_round_rect (gaps at the corner joints gone). Gradients: TPDF dither on fully covered pixels. Mono SVGs draw in th.text1 via k_image (no black OpenAI on dark); k_icon_png trims to opaque bounds. Gallery: SVG logo card on a grid, distinct avatars, glass over real content, layers sample. Paper accent deepened to 4.6:1. kit tests PASS.
- 2026-12-02: buttons: primary gets a dithered top-lit gradient + edge light, secondary moves to s3 + border_bright (was invisible on s1). Glass sheet gets a soft two-layer shadow; k_glow uses a Gaussian falloff; skeletons on s3. Avatars: tinted disc + same-hue semibold initials. KIT.md updated (elevation cues, elev_fill, k_edge_light, k_image_src, mono SVG text colour, icon trimming). After set saved to out/review/kit/after/. kit tests PASS, overflow 0.
