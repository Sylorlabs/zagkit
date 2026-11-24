# Zag UI Toolkit: Scope & Constraints V1.0

Generated: 2026-10-05

## Purpose

This scope document defines the exact feature set, performance targets, and architectural constraints for the Zag UI Toolkit. It is the source of truth for all implementation decisions.

**Status**: Under active scoping

---

## 1. Non-Negotiable Capabilities

### Rendering Model

| Capable of                                                       | Not required yet                           |
|------------------------------------------------------------------|--------------------------------------------|
| Instant native rendering via Zag                               | Generic DOM/layout engine                  |
| Real-time photorealistic shadows with environmental lighting    | Generic shadow filters                     |
| Physics-based lighting simulation                                | Basic drop shadows                         |
| Real-time 3D scene construction                                   | Immediate mode                          |
| Sub-millisecond layout recalculations                            | Re-render visible UI with every property change |
| Hardware-accelerated GPU pipeline                              | No GPU acceleration                        |

### Core Principles

- **Speed**: No JavaScript dependency. Zero-runtime overhead between UI definition and screen.
- **Size**: Gzipped core runtime must stay below 64KB (includes all primitives and layout engine).
- **Design Bar**: No demo-only UI quality. Polished defaults, typographic rhythm, spacing, and orthogonality by default.
- **Portability**: Platform-agnostic. Targetable to terminal, native GUI, or web.

---

## 2. Feature Set (V1.0)

### 2.1 Layout System

- **Primitives**: Absolute, relative, grid, flex, block
- **Units**: Pixels (px), % (relative parent), em/vw/vh, and `fr` (fractional)
- **Constraints**: Max/min/fit-content, auto-sizing
- **Responsiveness**: Parent-relative sizing, breakpoints, media queries
- **Media**: Container-aware scrolling, overflow handling

### 2.2 Typography

```
- Font loading: Add-on, user-can-defined学科建设
```

- Pre-cam lists: Croatian, Russian, and ANSI
- Line height and text alignment
- BIDI text support

### 2.3 Shadow & Lighting

- **Shadows**: Ambient shadow bands (multiple directions, occlusion-aware)
- **Shadows**: Fixed-point distance-based for distance-based occlusion
- **Lighting**: Point light sources, ambient, directional, volume reflectivity
- **Environment**: Globular environment maps, dynamic occlusion, per-surface response

### 2.4 3D & Graphics

- **3D Scene Graph**: Full scene hierarchy (camera, transforms, scene nodes)
- **Rendering**: Real-time environment, dynamic lighting, anti-aliasing, anti-occlusion
- **Compositing**: Layer hierarchy, alpha blending, z-depth, 3D collation

### 2.5 Theme & Theming

- **Colors**: Full HSLA palette management
- **Spacing**: Tokenized design system (1–320 scale)
- **Typography**: Modeled systems

### 2.6 Input & Events

- **Layout**: Single/multi-touch input coords, active region hit testing
- **Events**: Click, enter, focus, blur, motion, drag, lift, pause, end, window events
- **Events**: Custom event binding (event emitter pattern), async event handling

### 2.7 State & Lifecycle

- **State Management**: Full reactive state with change listeners
- **Lifecycle**: Component-aware mount/unmount, dispose hook, reactive state updates

---

## 3. Performance Targets (V1.0)

| Metric               | Target                                    | Measurement Method |
|----------------------|-------------------------------------------|--------------------|
| Startup time          | < 1ms (native) or < 10ms (web)             | Benchmarking suite |
| First frame          | < 5ms (native) or < 10ms (web)             | Benchmarking suite |
| Frame budget         | < 16ms (60fps)                             | Benchmarking suite |
| Layout recalc         | < 0.5ms (native) or < 1ms (web)            | Benchmarking suite |
| Render thread         | < 2ms (native) or < 5ms (web)              | Benchmarking suite |
| Total engine size     | < 50KB gzipped (core engine)               | Build artifact     |
| Compositor overhead   | < 1µs (native) or < 10µs (web)             | Benchmarking suite |

---

## 4. Architecture Constraints

- **No**: No JavaScript, no DOM, no CSS, no runtime garbage collection, no interpreter overhead
- **Yes**: Full Zig-based UI engine (native code), no runtime interpretation of UI code
- **Yes**: Component-first, property-driven rendering model (like React/Solid without DOM/runtime overhead)
- **No**: No scripting, no virtual machine, no JIT

---

## 5. Design Principles

- **Visual Hierarchy**: Every component is designed to work with and without other components.
- **Typography**: Offsets, line height, and negative controls are designed for balanced whitespace.
- **Color Theory**: All color palettes use relationships that are perceptually consistent on light and dark surfaces.
- **Spacing & Alignment**: Uses negative controls for subtle emphasis, visual balance, and clarity.
- **Micro-interactions**: Draws user attention to key items with specialized easing and timing.
- **Orthogonal Layout**: All layouts are responsive but always use an orthogonal grid system.

---

## 6. Open Questions

| Question | Pending Resolution |
|----------|--------------------|
| **Language Bindings**: Should the UI toolkit expose a `.zag` interface or be used strictly from Zig code? | Awaiting internal decision |
| **Media Scaling**: Should the toolkit provide media query support for responsive UIs? | To be decided |
| **Shadow Banding**: Is the required feature `ambient_shadow_bands` or `distance-based occlusion`? | To be decided |
| **Environment Maps**: Explicit environment map support added, or is simple HDRI sufficient? | To be decided |
| **Theme System**: Should themes be runtime-configurated or baked into the UI lifecycle? | To be decided |
| **3D Engine Targets**: Retained scene graph for 3D rendering or immediate mode only? | To be decided |
| **Input Handling**: Single/multi-touch or also external device input? | To be decided |
| **State Management**: Progress on event/state binding (author's preference?) | Awaiting internal decision |

---

## 7. Next Steps

1. Define Zag component API and component lifecycle conventions  
2. Draft the rendering pipeline (GPU shoupass: light shading, occlusion culling)  
3. Establish foundation for shadow/lighting engine  
4. Define input/event handling model  
5. Create sample component with state lifecycle  

---

**Approved by**: User (in planning)  
**Version**: 1.0  
**Status**: Draft  
**Date**: 2026-10-05
