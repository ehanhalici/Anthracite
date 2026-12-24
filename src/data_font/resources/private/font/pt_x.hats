implement pt_x(f, i) =
    case+ f of
    | @FONT(s) => let
            val v = arrayptr_get_at<OutlineCoord>(s.xs, i2sz(i))
        in
            fold@(f);
            v
        end

implement pt_y(f, i) =
    case+ f of
    | @FONT(s) => let
            val v = arrayptr_get_at<OutlineCoord>(s.ys, i2sz(i))
        in
            fold@(f);
            v
        end

implement pt_on(f, i) =
    case+ f of
    | @FONT(s) => let
            val v = bufn_get(s.fl, i)
        in
            fold@(f);
            v
        end

implement end_set(f, i, v) =
    case+ f of
    | @FONT(s) => let
            val () = arrayptr_set_at<ContourEnd>(s.ends, i2sz(i), v)
        in
            fold@(f)
        end

implement end_get(f, i) =
    case+ f of
    | @FONT(s) => let
            val v = arrayptr_get_at<ContourEnd>(s.ends, i2sz(i))
        in
            fold@(f);
            v
        end

implement set_x(f, i, x) =
    case+ f of
    | @FONT(s) => let
            val () = arrayptr_set_at<OutlineCoord>(s.xs, i2sz(i), x)
        in
            fold@(f)
        end

implement set_fl(f, i, v) =
    case+ f of
    | @FONT(s) => let
            val () = bufn_set(s.fl, i, v)
        in
            fold@(f)
        end

fun component_in{c,n,o,l,p,g:nat | o + l <= n; p <= l}(
    reports: &WorkReports >> WorkReports,
    b: !BufN(c),
    n: int(n),
    o: int(o),
    l: int(l),
    p: int(p),
    glyphs: int(g)
):<1> ComponentReadOf(p, l) = let
    val len = bufn_len(b)
in
    if n = len then
        glyph_component_read(b, o, l, p, glyphs)
    else let
        val () = file_image_mismatch_noted(reports)
    in
        InvalidComponent()
    end
end

implement component_at(f, n, o, l, p) =
    case+ f of
    | @FONT(s) => let
            val () = buf_index_var(s.file)
            val result = component_in(s.reports, s.file, n, o, l, p, s.info.info.glyphs)
            val () = buf_unindex_var(s.file)
        in
            fold@(f);
            result
        end

implement font_outline_box(f) =
    case+ f of
    | @FONT(s) => let
            val box = outline_pixel_box(s.xs, s.ys, s.npts)
        in
            fold@(f);
            box
        end

fn sweep_mode(d: Decomposed):<> GraySweep =
    case+ d of
    | DecomposeDrawn() => SweepDraw()
    | DecomposeInvalid() => SweepBlank()

implement font_outline_draw(f, box, x0, y0, w, h) =
    case+ f of
    | @FONT(s) => let
            var st: GrayState = gray_start(w, h)
            val drawn = outline_decompose(
                s.cells,
                s.arcs,
                st,
                s.xs,
                s.ys,
                s.fl,
                s.ends,
                s.npts,
                s.nends,
                box_origin_x(box),
                box_origin_y(box)
            )
            val () = gray_sweep(s.cells, sweep_mode(drawn), s.atlas, x0, y0, w, h)
        in
            fold@(f)
        end

implement atlas_get(f, x, y) =
    case+ f of
    | @FONT(s) => let
            val v = bufn_get(s.atlas, y * 1024 + x)
        in
            fold@(f);
            v
        end

implement cache_row(f, slot) =
    case+ f of
    | @FONT(s) => let
            val row = arrayptr_get_at<GlyphCacheRow>(s.cache, i2sz(slot))
        in
            fold@(f);
            row
        end

implement cache_set_row(f, slot, row) =
    case+ f of
    | @FONT(s) => let
            val () = arrayptr_set_at<GlyphCacheRow>(s.cache, i2sz(slot), row)
        in
            fold@(f)
        end

implement cache_free_row(f, slot) = cache_set_row(f, slot, glyph_cache_row_free())

(* The uploaded rectangle lies inside the 1024 x 1024 atlas: the types of its origin and size say so. *)
fun upload_rect{x,y,w,h:nat | w > 0; h > 0; x + w <= 1024; y + h <= 1024}(
    a: !BufN(FONT_ATLAS_BYTES),
    r: !Rend,
    tex: Tex,
    x: int(x),
    y: int(y),
    w: int(w),
    h: int(h)
):<1> void = let
    prval pf = mul_make{h - 1,1024}()
in
    rend_tex_sub_r8(pf | r, tex, x, y, w, h, a, 1024, y * 1024 + x)
end

(* The one out of date is freed after the new one is made: making it draws the quads that still wait. *)
implement ensure_tex(f, r) =
    case+ f of
    | @FONT(s) => let
            val () =
                if tex_is_none(s.tex) then let
                    val () = s.tex := rend_tex_r8(r, s.aw, s.ah)
                    val () = rend_tex_free(r, s.old_tex)
                    val () = s.old_tex := tex_none()
                    val () = s.tally := work_tally_count(s.tally, CountAtlasUploads())
                in
                    upload_rect(s.atlas, r, s.tex, 0, 0, s.aw, s.ah)
                end else
                    ()
        in
            fold@(f)
        end

implement font_close(f, r) = let
    val+ @FONT(s) = f
    val () = rend_tex_free(r, s.tex)
    val () = rend_tex_free(r, s.old_tex)
    val () = s.tex := tex_none()
    val () = s.old_tex := tex_none()
    prval () = fold@(f)
in
    font_free(f)
end

implement upload_atlas(f, r, tex, x, y, w, h) =
    case+ f of
    | @FONT(s) => let
            val () = s.tally := work_tally_count(s.tally, CountAtlasUploads())
            val () = upload_rect(s.atlas, r, tex, x, y, w, h)
        in
            fold@(f)
        end

#include "data_font/resources/private/font_native_binding_impl.hats"
staload "data_font/resources/font_document_metrics.sats"
#include "data_font/resources/private/font_document_metrics_impl.hats"
#include "data_font/resources/private/font_native_shape_impl.hats"
#include "data_font/resources/private/font_native_coverage_impl.hats"
#include "data_font/resources/private/font_text_owner_impl.hats"

implement font_outline_is_cff(f) =
    case+ f of
    | @FONT(s) => let
            val is_cff =
                if s.info.present then (
                    case+ s.info.info.outline of
                    | OutlineTrueType() => false
                    | OutlineCff() => true
                ) else
                    false
        in
            fold@(f);
            is_cff
        end

implement font_cff_glyph_window(f, gid) =
    case+ f of
    | @FONT(s) => let
            val res = sfnt_cff_glyph_window(s.file, s.cff_ctx, gid)
        in
            fold@(f);
            res
        end

implement font_cff_glyph_subrs(f, gid) =
    case+ f of
    | @FONT(s) => let
            val res = sfnt_cff_glyph_subrs(s.file, s.cff_ctx, gid)
        in
            fold@(f);
            res
        end

implement font_cff_glyph_matrices(f, gid) =
    case+ f of
    | @FONT(s) => let
            val res = sfnt_cff_glyph_matrices(s.file, s.cff_ctx, gid)
        in
            fold@(f);
            res
        end

implement font_cff_operand(f, image, offset, length, p) =
    case+ f of
    | @FONT(s) => let
            val res = sfnt_cff_operand(s.file, image, offset, length, p)
        in
            fold@(f);
            res
        end

implement font_cff_gsubr(f, subrs, operand) =
    case+ f of
    | @FONT(s) => let
            val res = sfnt_cff_gsubr(s.file, subrs, operand)
        in
            fold@(f);
            res
        end

implement font_cff_lsubr(f, subrs, operand) =
    case+ f of
    | @FONT(s) => let
            val res = sfnt_cff_lsubr(s.file, subrs, operand)
        in
            fold@(f);
            res
        end

implement font_cff_stk_get(f, i) =
    case+ f of
    | @FONT(s) => let
            val v = arrayptr_get_at<Cff16>(s.cff_stk, i2sz(i))
        in
            fold@(f);
            v
        end

implement font_cff_stk_set(f, i, v) =
    case+ f of
    | @FONT(s) => let
            val () = arrayptr_set_at<Cff16>(s.cff_stk, i2sz(i), v)
        in
            fold@(f)
        end
