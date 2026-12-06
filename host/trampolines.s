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

// zk_msg_ret(recv, sel, a2, a3, a4, a5, a6, out) -> x0
//
// objc_msgSend with the floating-point return registers captured. Methods that
// return an NSPoint / NSSize / NSRect (two to four doubles in v0..v3) or a bare
// CGFloat (v0) cannot be read through the integer-returning externs: the
// doubles never reach x0. This forwards the send unchanged (x0..x6 are the
// objc_msgSend arguments; x7 is NOT forwarded), then stores d0..d3 at `out`
// and returns x0 as usual, so one call serves integer, object and float
// returns. Used by host/macos.zag's event pump (pointer, scroll, view size).
.globl _zk_msg_ret
.p2align 2
_zk_msg_ret:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x7, [sp, #16]
    bl _objc_msgSend
    ldr x7, [sp, #16]
    stp d0, d1, [x7]
    stp d2, d3, [x7, #16]
    ldp x29, x30, [sp], #32
    ret
