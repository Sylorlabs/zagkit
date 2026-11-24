// host/trampolines.s — the three float-shaped `objc_msgSend` trampolines.
//
// WHY THIS EXISTS
// ---------------
// The compiler audits `objc_msgSend_f64`, `_f64x2` and `_f64x4` (std/uikit.zag
// uses them), but on the `--dynamic` link path it emits a reference to a symbol
// with that *exact* name, and no such symbol exists in libobjc:
//
//   znc macos-arm64 link: unresolved or ambiguous external symbol: _objc_msgSend_f64x4
//
// On arm64 the shapes are ABI-compatible with plain `objc_msgSend`: the receiver
// and selector arrive in x0/x1 and the float arguments in v0..v3 exactly as a
// real send expects, so each alias is a single tail branch. Defining them here
// closes the gap without a C shim, a library, or a compiler change.
//
// This is glue, not a dependency: three symbols, one instruction each, and
// nothing to maintain.

.text

.globl _objc_msgSend_f64
.p2align 2
_objc_msgSend_f64:
    b _objc_msgSend

.globl _objc_msgSend_f64x2
.p2align 2
_objc_msgSend_f64x2:
    b _objc_msgSend

.globl _objc_msgSend_f64x4
.p2align 2
_objc_msgSend_f64x4:
    b _objc_msgSend

.globl _objc_msgSend_f32x3
.p2align 2
_objc_msgSend_f32x3:
    b _objc_msgSend
