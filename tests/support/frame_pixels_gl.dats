(* OpenGL: read back from the buffer that is drawn into. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
staload "gfx/gfx.sats"
staload "gfx_gl/gl.sats"
staload "support/frame_pixels.sats"
staload "font/resources/font_gl_airlock.sats"
#include "support/frame_pixels_sample.hats"

implement frame_pixels_read(r, x, y, w, h, b) =
    if w < 1 orelse h < 1 orelse h > bufn_capacity(b) / 4 / w then
        frame_box_failed()
    else
        font_gl_read_raw(x, y, w, h, GL_RGBA, GL_UNSIGNED_BYTE, bufn_ptr(b))

implement frame_finish(r) = glFinish()
