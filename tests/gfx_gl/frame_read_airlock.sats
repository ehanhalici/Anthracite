staload "gfx_gl/gl.sats"

(* GPU ABI only; callers use the checked owned-buffer adapter (support/frame_pixels_gl.dats). *)
fun font_gl_read_raw(
    x: int,
    y: int,
    w: int,
    h: int,
    format: GlEnum,
    kind: GlEnum,
    p: ptr
): void = "mac#glReadPixels"
