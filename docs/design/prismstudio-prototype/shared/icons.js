/* ============================================================================
   Icon set — one grid, one weight.
   16×16 box, strokes on the 2px grid, 1.5 default stroke, currentColor.
   Drawn as geometry rather than sourced from a pack so every glyph shares the
   same optical weight and corner radius.
   ========================================================================== */

const ICONS = {
  /* --- tools ------------------------------------------------------------ */
  cursor:   '<path d="M3.2 2.4l8.4 5.3-3.5.8 1.7 4.2-1.6.6-1.7-4.3-2.6 2.2z"/>',
  route:    '<path d="M2.6 13.4V6.6a3 3 0 013-3h6.2"/><path d="M9.4 1.4l2.6 2-2.6 2"/>',
  measure:  '<path d="M2.2 9.6l7.4-7.4 4.2 4.2-7.4 7.4z"/><path d="M4.6 7l1.5 1.5M7 4.6l1.5 1.5M2.6 12.6l.9-.9"/>',
  place:    '<path d="M8 3v10M3 8h10"/>',
  move:     '<path d="M8 2.6v10.8M2.6 8h10.8"/><path d="M6.2 4.4L8 2.6l1.8 1.8M6.2 11.6L8 13.4l1.8-1.8M4.4 6.2L2.6 8l1.8 1.8M11.6 6.2L13.4 8l-1.8 1.8"/>',
  rotate:   '<path d="M12.8 8a4.8 4.8 0 11-1.5-3.4"/><path d="M12.8 2.6v2.6h-2.6"/>',
  scale:    '<path d="M3 6.6V3h3.6M13 9.4V13H9.4"/><path d="M3.2 3.2l9.6 9.6"/>',
  snap:     '<path d="M2.6 6V2.6H6M10 2.6h3.4V6M13.4 10v3.4H10M6 13.4H2.6V10"/><circle cx="8" cy="8" r="1.4"/>',
  grid:     '<path d="M2.6 6h10.8M2.6 10h10.8M6 2.6v10.8M10 2.6v10.8"/>',
  fit:      '<path d="M2.6 6V2.6H6M10 2.6h3.4V6M13.4 10v3.4H10M6 13.4H2.6V10"/>',
  orbit:    '<circle cx="8" cy="8" r="2.8"/><ellipse cx="8" cy="8" rx="6.2" ry="2.4"/>',
  zoomIn:   '<circle cx="7" cy="7" r="4"/><path d="M10 10l3.4 3.4M5.2 7h3.6M7 5.2v3.6"/>',
  zoomOut:  '<circle cx="7" cy="7" r="4"/><path d="M10 10l3.4 3.4M5.2 7h3.6"/>',

  /* --- object / scene --------------------------------------------------- */
  cube:     '<path d="M2.8 5.4L8 2.6l5.2 2.8v5.2L8 13.4l-5.2-2.8z"/><path d="M2.8 5.4L8 8.2l5.2-2.8M8 8.2v5.2"/>',
  plate:    '<path d="M2.4 6.6l5.6-2.8 5.6 2.8v2.8L8 12.2 2.4 9.4z"/><path d="M2.4 6.6L8 9.4l5.6-2.8"/>',
  chamber:  '<path d="M4 4.8l4-2 4 2v6.4l-4 2-4-2z"/><path d="M4 4.8l4 2 4-2M8 6.8v6.4"/>',
  tile:     '<rect x="3" y="3" width="10" height="10" rx="1"/><path d="M3 6.4h10M3 9.6h10M6.4 3v10M9.6 3v10"/>',
  emitter:  '<circle cx="8" cy="8" r="1.7"/><path d="M8 2.2v1.9M8 11.9v1.9M2.2 8h1.9M11.9 8h1.9"/>',
  detector: '<path d="M8 2.4l4.6 5.6L8 13.6 3.4 8z"/><circle cx="8" cy="8" r="1.1"/>',
  waveguide:'<path d="M2.6 12.6c3.2 0 3.8-8.4 10.8-8.4"/><circle cx="2.6" cy="12.6" r="1.1"/><circle cx="13.4" cy="4.2" r="1.1"/>',
  layers:   '<path d="M8 2.4l5.6 2.8L8 8 2.4 5.2z"/><path d="M2.4 8.4L8 11.2l5.6-2.8M2.4 11.2L8 14l5.6-2.8"/>',

  /* --- panels / tree ---------------------------------------------------- */
  eye:      '<path d="M1.8 8S4.2 4.4 8 4.4 14.2 8 14.2 8 11.8 11.6 8 11.6 1.8 8 1.8 8z"/><circle cx="8" cy="8" r="1.6"/>',
  eyeOff:   '<path d="M2.6 3.4l10.8 9.2"/><path d="M4.6 5.4C3 6.4 1.8 8 1.8 8S4.2 11.6 8 11.6c.9 0 1.7-.2 2.5-.5"/><path d="M6.8 4.6c.4-.1.8-.2 1.2-.2 3.8 0 6.2 3.6 6.2 3.6s-.6 1-1.7 2"/>',
  lock:     '<rect x="3.6" y="7" width="8.8" height="6.4" rx="1.2"/><path d="M5.6 7V5.6a2.4 2.4 0 014.8 0V7"/>',
  chevronR: '<path d="M6.2 4L10 8l-3.8 4"/>',
  chevronD: '<path d="M4 6.2L8 10l4-3.8"/>',
  chevronU: '<path d="M4 9.8L8 6l4 3.8"/>',
  folder:   '<path d="M2.4 4.6h4l1.4 1.8h5.8v6.2a.8.8 0 01-.8.8H3.2a.8.8 0 01-.8-.8z"/>',
  search:   '<circle cx="7" cy="7" r="4.1"/><path d="M10.1 10.1L14 14"/>',

  /* --- actions ---------------------------------------------------------- */
  plus:     '<path d="M8 3.2v9.6M3.2 8h9.6"/>',
  minus:    '<path d="M3.2 8h9.6"/>',
  close:    '<path d="M4.2 4.2l7.6 7.6M11.8 4.2l-7.6 7.6"/>',
  check:    '<path d="M3.4 8.4l3.1 3.1 6.1-6.6"/>',
  trash:    '<path d="M3.2 5.2h9.6M6.4 5.2V3.6h3.2v1.6"/><path d="M4.6 5.2l.6 7.4a.8.8 0 00.8.8h4a.8.8 0 00.8-.8l.6-7.4"/>',
  duplicate:'<rect x="5.6" y="5.6" width="8" height="8" rx="1.2"/><path d="M10.4 5.6V3.6a1.2 1.2 0 00-1.2-1.2H3.6a1.2 1.2 0 00-1.2 1.2v5.6a1.2 1.2 0 001.2 1.2h2"/>',
  undo:     '<path d="M3 8a5 5 0 105-5H5.4"/><path d="M7.4 1.4L5 3l2.4 1.6"/>',
  redo:     '<path d="M13 8a5 5 0 11-5-5h2.6"/><path d="M8.6 1.4L11 3 8.6 4.6"/>',
  save:     '<path d="M3 3.4a.8.8 0 01.8-.8h6.4l2.8 2.8v7.2a.8.8 0 01-.8.8H3.8a.8.8 0 01-.8-.8z"/><path d="M5.6 2.6v3.6h4.8V2.6M5.6 13.4v-3.8h4.8v3.8"/>',
  sliders:  '<path d="M2.6 5h4M9.4 5h4M2.6 11h5.2M10.6 11h2.8"/><circle cx="8" cy="5" r="1.4"/><circle cx="9.4" cy="11" r="1.4"/>',

  /* --- simulation ------------------------------------------------------- */
  play:     '<path d="M4.4 2.8l8 5.2-8 5.2z" fill="currentColor" stroke="none"/>',
  pause:    '<rect x="3.8" y="2.8" width="3" height="10.4" rx=".6" fill="currentColor" stroke="none"/><rect x="9.2" y="2.8" width="3" height="10.4" rx=".6" fill="currentColor" stroke="none"/>',
  step:     '<path d="M3.4 2.8l6.6 5.2-6.6 5.2z" fill="currentColor" stroke="none"/><rect x="11" y="2.8" width="1.8" height="10.4" rx=".4" fill="currentColor" stroke="none"/>',
  reset:    '<path d="M3 8a5 5 0 105-5H5.4"/><path d="M7.4 1.4L5 3l2.4 1.6"/>',
  waveform: '<path d="M2 10V6h3v4h3V6h3v4h3"/>',

  /* --- state ------------------------------------------------------------ */
  warning:  '<path d="M8 2.2l6.1 11.4H1.9z"/><path d="M8 6.4v3.2M8 11.4v.1"/>',
  error:    '<circle cx="8" cy="8" r="5.8"/><path d="M8 5v3.6M8 10.8v.1"/>',
  info:     '<circle cx="8" cy="8" r="5.8"/><path d="M8 7.4v3.2M8 5.2v.1"/>',
  link:     '<path d="M6.6 9.4a2.4 2.4 0 010-3.4l1.6-1.6a2.4 2.4 0 013.4 3.4l-1 1"/><path d="M9.4 6.6a2.4 2.4 0 010 3.4l-1.6 1.6a2.4 2.4 0 01-3.4-3.4l1-1"/>',

  /* --- appearance ------------------------------------------------------- */
  sun:      '<circle cx="8" cy="8" r="2.8"/><path d="M8 1.6v1.6M8 12.8v1.6M1.6 8h1.6M12.8 8h1.6M3.5 3.5l1.1 1.1M11.4 11.4l1.1 1.1M12.5 3.5l-1.1 1.1M4.6 11.4l-1.1 1.1"/>',
  moon:     '<path d="M12.6 9.6A5.4 5.4 0 015.4 3a5.6 5.6 0 107.2 6.6z"/>',
  glass:    '<rect x="2.6" y="3.4" width="10.8" height="9.2" rx="2"/><path d="M4.4 5.6l3.2 4.8" opacity=".55"/><path d="M9.6 5.8l1.8 2.6" opacity=".35"/>',
  blur:     '<circle cx="8" cy="8" r="5.8" opacity=".35"/><circle cx="8" cy="8" r="3.8" opacity=".6"/><circle cx="8" cy="8" r="1.8"/>',
  shadow:   '<rect x="2.6" y="2.6" width="8" height="8" rx="1.2"/><path d="M5.4 13.4h8v-8" opacity=".45"/>',
  light:    '<path d="M8 1.8a3.6 3.6 0 012.2 6.4c-.4.3-.6.7-.6 1.2v.6H6.4v-.6c0-.5-.2-.9-.6-1.2A3.6 3.6 0 018 1.8z"/><path d="M6.4 11.8h3.2M7 13.6h2"/>',
  palette:  '<path d="M8 2.2a5.8 5.8 0 000 11.6c1 0 1.4-.6 1.4-1.4 0-.9.5-1.4 1.4-1.4h1.4c.8 0 1.4-.6 1.4-1.4A5.8 5.8 0 008 2.2z"/><circle cx="5.6" cy="6.2" r=".9" fill="currentColor" stroke="none"/><circle cx="8.4" cy="5" r=".9" fill="currentColor" stroke="none"/><circle cx="10.6" cy="7.2" r=".9" fill="currentColor" stroke="none"/>',
  type:     '<path d="M3 4.2V2.8h10v1.4M8 2.8v10.4M6.2 13.2h3.6"/>',
  keyboard: '<rect x="2" y="4.4" width="12" height="7.2" rx="1.4"/><path d="M4.4 6.8h.1M6.6 6.8h.1M8.8 6.8h.1M11 6.8h.1M4.4 9.2h.1M11 9.2h.1M6.4 9.2h3.2"/>',

  /* --- arrows ----------------------------------------------------------- */
  arrowUp:    '<path d="M8 12.4V3.6M4.6 7L8 3.6 11.4 7"/>',
  arrowDown:  '<path d="M8 3.6v8.8M4.6 9L8 12.4 11.4 9"/>',
  arrowLeft:  '<path d="M12.4 8H3.6M7 4.6L3.6 8 7 11.4"/>',
  arrowRight: '<path d="M3.6 8h8.8M9 4.6L12.4 8 9 11.4"/>',
  drag:       '<circle cx="6" cy="5" r=".9" fill="currentColor" stroke="none"/><circle cx="10" cy="5" r=".9" fill="currentColor" stroke="none"/><circle cx="6" cy="8" r=".9" fill="currentColor" stroke="none"/><circle cx="10" cy="8" r=".9" fill="currentColor" stroke="none"/><circle cx="6" cy="11" r=".9" fill="currentColor" stroke="none"/><circle cx="10" cy="11" r=".9" fill="currentColor" stroke="none"/>'
};

/**
 * @param {string} name  key in ICONS
 * @param {number} size  rendered px (grid is 16)
 * @param {number} sw    stroke width
 */
function icon(name, size = 16, sw = 1.5) {
  const body = ICONS[name] || ICONS.cube;
  return `<svg width="${size}" height="${size}" viewBox="0 0 16 16" fill="none"
    stroke="currentColor" stroke-width="${sw}" stroke-linecap="round" stroke-linejoin="round"
    aria-hidden="true" focusable="false">${body}</svg>`;
}

window.ICONS = ICONS;
window.icon = icon;
