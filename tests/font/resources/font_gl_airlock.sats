staload "mem.sats"
staload "gfx_gl/gl.sats"

fun font_gl_read_pixels(b: !Buf, w: int, h: int): void
(* GPU ABI only; callers use the checked owned-buffer adapter above. *)
fun font_gl_read_raw(
    x: int,
    y: int,
    w: int,
    h: int,
    format: GlEnum,
    kind: GlEnum,
    p: ptr
): void = "mac#glReadPixels"
