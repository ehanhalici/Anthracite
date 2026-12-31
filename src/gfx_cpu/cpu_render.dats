(* The renderer of gfx/gfx.sats with the processor alone. Drawing is written down as a list of pieces
   first (cpu_list.sats); the pixels are touched when the surface asks for the frame, and only in the
   bands of rows whose digest changed (cpu_bands.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "foundation/palette.sats"
staload "foundation/instant.sats"
staload "os/cstr.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx/slant_dots.sats"
staload "gfx_cpu/cpu_ink.sats"
staload _ = "gfx_cpu/cpu_ink.dats"
staload "gfx_cpu/cpu_place.sats"
staload "gfx_cpu/cpu_rows.sats"
staload _ = "gfx_cpu/cpu_rows.dats"
staload "gfx_cpu/cpu_bands.sats"
staload _ = "gfx_cpu/cpu_bands.dats"
staload "gfx_cpu/cpu_round.sats"
staload "gfx_cpu/cpu_textures.sats"
staload "gfx_cpu/cpu_blur.sats"
staload "gfx_cpu/cpu_list.sats"
staload _ = "gfx_cpu/cpu_list.dats"
staload "gfx_cpu/cpu_paint.sats"
staload "gfx_cpu/gfx_state.sats"
staload "gfx_cpu/frame_out.sats"
staload "core_runtime/performance.sats"

#include "foundation/quotient.hats"

(* Private implementation groups share this owner and its linear representation. *)
#include "gfx_cpu/private/render/canvas.hats"
#include "gfx_cpu/private/render/frame_start.hats"
#include "gfx_cpu/private/render/painting.hats"
#include "gfx_cpu/private/render/pieces.hats"

implement rend_slant(r, x, y, way, dots, thick, c) = slant_dots(r, x, y, way, dots, dots, thick, c)

#include "gfx_cpu/private/render/lending.hats"
