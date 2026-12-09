#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_font/resources/font.sats"
staload "core_render/render.sats"
staload "core_render/gl.sats"
staload "ui_workspace/visual/visual_paint.sats"
staload "ui_workspace/visual/visual_decor.sats"

implement visual_leaf_background(f, r, d, a, b, colx, oy, scroll, lh, ph, style, scratch) = let
    val () =
        if ine(anth_iand(style, STYLE_HIGH), 0) then
            visual_draw_band(f, r, d, a, b, colx, oy, scroll, lh, ph, 0, lh, col_highbg(), scratch)
        else
            ()
in
    if ine(anth_iand(style, STYLE_CODE), 0) then
        visual_draw_band(f, r, d, a, b, colx, oy, scroll, lh, ph, 0, lh, col_codebg(), scratch)
    else
        ()
end
(* visual_leaf_rules lives in visual_paint.dats: a rule is placed per visual row. *)
