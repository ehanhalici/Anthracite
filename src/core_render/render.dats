#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "core_render/render_layout.hats"

staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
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

macdef RENDER_CLIP_INITIAL_COUNT = 16

(* The nested clips, the last pushed at count - 1. *)
datavtype ClipStack =
    {l:addr}{c:pos}{k:nat | k <= c} ClipStack of (
        arrayptr(RenderClipBox, l, c),
        size_t(c),
        size_t(k)
    )

datavtype Rend_ =
    REND of @{
        prog = uint,
        blur_prog = uint,
        rect_prog = uint,
        blur_tex = uint,
        vao = uint,
        vbo = uint,
        loc_view = UniformLoc,
        loc_mode = UniformLoc,
        loc_tex = UniformLoc,
        blur_loc_view = UniformLoc,
        blur_loc_tex = UniformLoc,
        blur_loc_pixel = UniformLoc,
        rect_loc_view = UniformLoc,
        rect_loc_size = UniformLoc,
        rect_loc_radii = UniformLoc,
        rect_loc_border = UniformLoc,
        rect_loc_params = UniformLoc,
        batch = Buf,
        clips = ClipStack,
        nvert = VertexCount,
        mode = Shade,
        tex = uint,
        vw = PxPos,
        vh = PxPos,
        (* the size of the blur texture; 0 before the first capture *)
        blur_w = PxNat,
        blur_h = PxNat
    }

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absviewtype). Kanit disi cast veya ham C yoktur. *)
assume Rend = Rend_

(* Private implementation groups share this owner and its linear representation. *)
#include "core_render/private/render/nested_clip.hats"
#include "core_render/private/render/u0.hats"
#include "core_render/private/render/rend_quad_pixels.hats"
