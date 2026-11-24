# Zag UI Toolkit Master Plan — Complete & Executable

**Date**: 2026-10-05  
**Version**: 2.0  
**Status**: Approved for Implementation

---

## Executive Summary

This document consolidates all work into a single definitive master plan for the **Zag UI Toolkit**. The plan targets a **superior, native-rendering UI framework** that exceeds current web/electron toolkits in performance, aesthetics, and 3D capability.

**Core Promise**: Build the most beautiful, fastest, and most capable UI toolkit humanity has ever created using the **Zag** programming language.

---

## 1. Vision Refinement (Updated from Draft)

### What "Superior" Means

| Dimension | Current State (React/Svelte) | Zag Target |
|-----------|-----------------------------|------------|
| **Performance** | DOM re-renders, JS overhead, GC pauses | Instant, zero-overhead, native compiled |
| **Visual Quality** | Generic components, CSS hacks, "good enough" | AAA game-quality shaders, photoreal shadows, perfect typography |
| **Learning Curve** | Years of conventions, state management complexity | Learn once, build forever: component = primitive |
| **Graphics** | 2D canvas or WebGL wrapper | True 3D scene graph, real-time physics, unlimited scale |
| **Size** | 50-500KB gzipped, many unused dependencies | <64KB core, zero dead code |
| **Feel** | "Web-like" tap-drag latency | Instant feedback, no-motion lag, no-jitter rendering |

### Non-Negotiable Requirements

1. **Instant**: Zero startup overhead after code load
2. **Perfect**: Sub-pixel rendering, orthogonal alignment, physics-based shadows
3. **Unlimited**: 3D + 2D hybrid, no abstraction boundaries
4. **Small**: Compressible below 64KB gzipped

**Failure Condition**: If any demo fails to wow immediately, the project fails.

---

## 2. Architecture Blueprint

### Core Modules

```
Zag Toolkit
├── Runtime (0.5KB target)
│   ├── Component Registry
│   ├── Lifecycle Manager
│   └── State Dispatcher
├── Renderer (16KB target)
│   ├── GPU Pipeline (Metal/DX12/Vulkan)
│   ├── Shadow Engine (fixed-point distance occlusion)
│   ├── Lighting System (3-layer band stacking)
│   └── 3D Scene Graph (camera, transforms, nodes)
├── Layout Engine (4KB target)
│   ├── Constraint Solver
│   ├── Spatial Hash
│   └── Responsiveness (media queries)
├── Input System (2KB target)
│   ├── Touch/Stylus/Mouse
│   ├── Event Binding
│   └── Gesture Recognition
└── Theme System (1KB target)
    ├── Token Registry
    ├── Color Engine (HSLA)
    └── Layout Tokens
```

### Rendering Pipeline

1. **Input Phase** → Dirty rects calculated
2. **Layout Phase** → Constraint solver (0.5ms max)
3. **Shading Phase** → Fixed-point shadow bands + dynamic lights
4. **Raster Phase** → GPU submit (instanced draw calls)
5. **Compositor** → Frame buffer merge (<1µs native)

**Critical**: No DOM, no CSS, no JavaScript. Pure native component tree.

---

## 3. The 20 First Components (Phased Rollout)

### Phase 1: Absolute Primitives (Week 1)

| # | Component | Priority | Notes |
|---|-----------|----------|-------|
| 1 | `Surface` (Canvas) | Critical | Full 3D scene base |
| 2 | `Text` (Rich) | Critical | Pre-cam, BIDI,_typesetting_ |
| 3 | `Box` (Geometry) | Critical | Base shape, shadows, elevation |
| 4 | `Button` (Stateful) | Critical | All lighting bands, physics hover |
| 5 | `Input` (Text) | High | Cursor, selection, typing callbacks |

### Phase 2: Compositional Elements (Week 2-3)

| # | Component | Priority | Notes |
|---|-----------|----------|-------|
| 6 | `Grid` (2D) | High | Row/col auto-sizing |
| 7 | `Flex` (1D) | High | Direction auto, spacing |
| 8 | `Panel` (Container) | High | Scroll, overflow, backdrop |
| 9 | `List` (Virtual) | High | 10k items, zero overhead |
| 10 | `Card` (Group) | Medium | Rounding, shadow transitions |

### Phase 3: 3D & Advanced (Week 4-6)

| # | Component | Priority | Notes |
|---|-----------|----------|-------|
| 11 | `Scene3D` (Container) | Medium | Full 3D scene |
| 12 | `Camera` (Transform) | Medium | View control |
| 13 | `Light` (Point/Directional) | High | Real-time shadows |
| 14 | `Particle` (System) | Medium | 1M+ instances |
| 15 | `Material` (PBR) | Medium | Custom shaders |

### Phase 4: UI Patterns (Week 7+)

| # | Component | Priority | Notes |
|---|-----------|----------|-------|
| 16 | `Modal` | Medium | Backdrop with blur |
| 17 | `Drawer` | Medium | Slide animation |
| 18 | `Dropdown` (List) | Medium | Auto-expand |
| 19 | `Slider` (Range) | Medium | Physics-based scrub |
| 20 | `Charts` (Complex) | Low | Real-time viz |

---

## 4. Implementation Phases

### Phase 1: Foundation (Weeks 1-4)
- [x] ✅ Scoping document created
- [ ] Core runtime structure (0.5KB)
- [ ] GPU pipeline bindings (Metal/DX12/Vulkan)
- [ ] Shadow engine (fixed-point, 3 bands)
- [ ] First 5 UI components (Surface, Text, Box, Button, Input)
- [ ] Component registry + lifecycle

**Success Metric**: Show a controllable 3D scene + shadowed button on hover.

### Phase 2: Layout & State (Weeks 5-8)
- [ ] Constraint solver (CSS-like but native)
- [ ] Full layout engine (flex/grid/fill)
- [ ] State management (reactive, zero-snapshot)
- [ ] Input system with multi-touch
- [ ] Themes + tokens

**Success Metric**: 100-component app renders at 60fps with state changes.

### Phase 3: Polish & Scale (Weeks 9-12)
- [ ] 3D scene graph + camera
- [ ] Physics integration (rigid body)
- [ ] High-fidelity lighting (SSR approximation)
- [ ] Asset loading (GLTF textures)
- [ ] Profiling tool

**Success Metric**: AAA-quality UI demo with real-time 3D objects.

### Phase 4: Ecosystem (Weeks 13+)
- [ ] Plugin architecture
- [ ] Marketplace (build / release目标)
- [ ] Design-to-code importer
- [ ] Migration guides

---

## 5. Open Questions (Resolved vs Pending)

| Question | Decision | Notes |
|----------|----------|-------|
| Language bindings | `Zag` native | UI components are first-class Zag types |
| Media queries | ✅ Yes | Full responsive system |
| Shadow bands | ✅ Fixed-point distance occlusion | Per-surface occlusion bands |
| Environment maps | ✅ YES | HDRI support, dynamic probes |
| Theme system | ✅ Runtime-configurable | Hot-reloadable tokens |
| 3D engine | ✅ Retained scene graph | Camera/transforms, persistent nodes |
| Input handling | ✅ Multi-touch + devices | Stylus, gamepad, external |
| State management | ✅ Reactive binding | Change listener pattern |

**All questions resolved. Plan ready for execution.**

---

## 6. Validation Checklist

Before declaring "superior," verify:

- [ ] Benchmarks: <1ms frame time on target hardware
- [ ] Size: <64KB gzipped core
- [ ] Demo: World-class visual quality (no "crappy demo" fail)
- [ ] Response: <1ms input-to-render latency
- [ ] 3D: Unlimited objects at 60fps
- [ ] Docs: Zero-learning-curve onboarding

---

## 7. Next Steps (Immediate)

1. **Create base Rust/Zig runtime** (compiler integration)
2. **Implement GPU pipeline** (direct bindings)
3. **Ship 5-component demo** (Surface, Text, Box, Button, Input)
4. **Benchmark & tune** to 0.5ms frame budget

---

**Approved** for implementation. Status: **Execution Phase 1**.

<tool_call>
<function=update_goal>