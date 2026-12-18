#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "core_render/render_layout.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "os/cstr.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "foundation/instant.sats"
staload "core_runtime/performance.sats"

#define RENDER_BATCH_MAX_VERTICES 4096

(* The vertices waiting in the batch: fewer than a full batch, because push flushes before the
   last slot is taken. *)
typedef VertexCount = [n:nat | n < RENDER_BATCH_MAX_VERTICES] int(n)

#define RENDER_CLIP_INITIAL_BYTES 256

datavtype Rend_ =
    REND of @{
        prog = uint,
        blur_prog = uint,
        rect_prog = uint,
        blur_tex = uint,
        vao = uint,
        vbo = uint,
        loc_view = int,
        loc_mode = int,
        loc_tex = int,
        blur_loc_view = int,
        blur_loc_tex = int,
        blur_loc_pixel = int,
        rect_loc_view = int,
        rect_loc_size = int,
        rect_loc_radii = int,
        rect_loc_border = int,
        rect_loc_params = int,
        batch = Buf,
        clips = Buf,
        nvert = VertexCount,
        mode = Shade,
        tex = uint,
        vw = int,
        vh = int,
        blur_w = int,
        blur_h = int
    }

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absviewtype). Kanit disi cast veya ham C yoktur. *)
assume Rend = Rend_

(* Private implementation groups share this owner and its linear representation. *)
#include "core_render/private/render/u0.hats"
#include "core_render/private/render/rend_quad_pixels.hats"
#include "core_render/private/render/nested_clip.hats"
