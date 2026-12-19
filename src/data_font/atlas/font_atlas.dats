#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

(* Atlas packing and texture upload orchestration. *)
staload "data_font/private/font_math.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/private/font_atlas.sats"

(* The reset reuses the boxes from the origin: the quads queued so far read the old glyphs there,
   so they are drawn first. A box packed without a reset is new (rend_tex_sub_r8 needs no flush). *)
fn reset_atlas(f: !Font, r: !Rend):<1> void = let
    val () = rend_flush(r)
    val () = clear_atlas(f)
    val () = clear_cache(f)
in
    drop_tex(f)
end

implement reserve{w,h}(f, r, bw, bh) = let
    val slot = font_atlas_plan(f, bw, bh)
    val () = if slot.reset then reset_atlas(f, r) else ()
    val () = font_set_pen_x(f, slot.x + bw + 2)
    val () = font_set_pen_y(f, slot.y)
    val () = font_set_row_h(f, slot.row)
in
    slot
end

implement upload(f, r, x, y, w, h) = let
    val () = ensure_tex(f, r)
    val tex = font_tex(f)
in
    upload_atlas(f, r, tex, x, y, w, h)
end
