(* The renderer of gfx/gfx.sats over a graphics card: clips, the batch and when it is drawn. The card
   itself is gfx_gpu/gpu_dev.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "gfx_gpu/vertex_layout.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/cstr.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "foundation/palette.sats"
staload "foundation/instant.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx/slant_dots.sats"
staload "gfx_gpu/gpu_dev.sats"
staload "gfx_gpu/gfx_state.sats"
staload "gfx_gpu/render_open.sats"
staload "core_runtime/performance.sats"

(* Private implementation groups share this owner and its linear representation. *)
#include "gfx_gpu/private/render/quad_room.hats"
#include "gfx_gpu/private/render/batch.hats"
#include "gfx_gpu/private/render/draws.hats"
