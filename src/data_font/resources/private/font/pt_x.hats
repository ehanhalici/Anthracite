fun bufn_zero_words(b: !BufN(FONT_COVERAGE_BYTES)): void = let
    val () = zero_words(b, 0, 16384)
in
    bufn_set_len(b, 0)
end

implement pt_x(f, i) =
    case+ f of
    | @FONT(s) => let
            val v = bufn_get32(s.xs, i)
        in
            fold@(f);
            v
        end

implement pt_y(f, i) =
    case+ f of
    | @FONT(s) => let
            val v = bufn_get32(s.ys, i)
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
            val () = bufn_set32(s.ends, i, v)
        in
            fold@(f)
        end

implement end_get(f, i) =
    case+ f of
    | @FONT(s) => let
            val v = bufn_get32(s.ends, i)
        in
            fold@(f);
            v
        end

fun edge_store{n:nat | n < EDGE_CAP}(
    f: !Font,
    n: int(n),
    x0: int,
    y0: int,
    x1: int,
    y1: int
): void =
    case+ f of
    | @FONT(s) => let
            val b = n * 4
            val () = bufn_set32(s.edges, b, x0)
            val () = bufn_set32(s.edges, b + 1, y0)
            val () = bufn_set32(s.edges, b + 2, x1)
            val () = bufn_set32(s.edges, b + 3, y1)
            val () = s.nedges := n + 1
        in
            fold@(f)
        end

implement edge_push(f, x0, y0, x1, y1) =
    if x0 = x1 andalso y0 = y1 then
        ()
    else let
        val n = font_get_edge_count(f)
    in
        if n >= FONT_MAX_EDGES then
            ()
        else
            edge_store(f, n, x0, y0, x1, y1)
    end

implement edge_get(f, e, k) =
    case+ f of
    | @FONT(s) => let
            val v = bufn_get32(s.edges, e * 4 + k)
        in
            fold@(f);
            v
        end

implement set_x(f, i, x) =
    case+ f of
    | @FONT(s) => let
            val () = bufn_set32(s.xs, i, x)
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
    b: !BufN(c),
    n: int(n),
    o: int(o),
    l: int(l),
    p: int(p),
    glyphs: int(g)
): ComponentReadOf(p, l) = let
    val len = bufn_len(b)
in
    if n = len then
        glyph_component_read(b, o, l, p, glyphs)
    else let
        val _ = file_image_mismatch()
    in
        InvalidComponent()
    end
end

implement component_at(f, n, o, l, p) =
    case+ f of
    | @FONT(s) => let
            val () = buf_index_var(s.file)
            val result = component_in(s.file, n, o, l, p, s.info.info.glyphs)
            val () = buf_unindex_var(s.file)
        in
            fold@(f);
            result
        end

implement zero_cov(f) =
    case+ f of
    | @FONT(s) => let
            val () = bufn_zero_words(s.cov)
        in
            fold@(f)
        end

implement cov_set(f, i, v) =
    case+ f of
    | @FONT(s) => let
            val () = bufn_set(s.cov, i, v)
        in
            fold@(f)
        end

implement cov_get(f, i) =
    case+ f of
    | @FONT(s) => let
            val v = bufn_get(s.cov, i)
        in
            fold@(f);
            v
        end

implement atlas_set(f, x, y, v) =
    case+ f of
    | @FONT(s) => let
            val () = bufn_set(s.atlas, y * 1024 + x, v)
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

implement cache_i(f, slot, k) =
    case+ f of
    | @FONT(s) => let
            val v = bufn_get32(s.cache, slot * 12 + k)
        in
            fold@(f);
            v
        end

implement cache_s(f, slot, k, v) =
    case+ f of
    | @FONT(s) => let
            val () = bufn_set32(s.cache, slot * 12 + k, v)
        in
            fold@(f)
        end

implement ensure_tex(f, r) =
    case+ f of
    | @FONT(s) => let
            val t0 = s.tex
            val fresh = (t0 = ztex())
            val t =
                if fresh then
                    rend_tex_r8(r, t0, s.aw, s.ah)
                else
                    t0
            val () =
                if fresh then (
                    performance_note(PERF_FONT_ATLAS_UPLOADS, 1);
                    glPixelStorei(GL_UNPACK_ROW_LENGTH, s.aw);
                    rend_tex_sub_bufn(r, t, 0, 0, s.aw, s.ah, s.atlas, 0);
                    glPixelStorei(GL_UNPACK_ROW_LENGTH, 0)
                ) else
                    ()
            val () = s.tex := t
        in
            fold@(f)
        end

(* The uploaded rectangle lies inside the 1024 x 1024 atlas; the origin is parsed once
   against it and a rectangle that leaves the atlas is not uploaded. *)
fun upload_rect{x,y:int}(
    a: !BufN(FONT_ATLAS_BYTES),
    r: !Rend,
    tex: uint,
    x: int(x),
    y: int(y),
    w: int,
    h: int
): void =
    if x < 0 then
        ()
    else if x >= 1024 then
        ()
    else if y < 0 then
        ()
    else if y >= 1024 then
        ()
    else if ile(w, 0) then
        ()
    else if ile(h, 0) then
        ()
    else if igt(iadd(airlock_int0(x), w), 1024) then
        ()
    else if igt(iadd(airlock_int0(y), h), 1024) then
        ()
    else let
        val () = performance_note(PERF_FONT_ATLAS_UPLOADS, 1)
        val () = glPixelStorei(GL_UNPACK_ROW_LENGTH, 1024)
        val () = rend_tex_sub_bufn(r, tex, x, y, w, h, a, y * 1024 + x)
    in
        glPixelStorei(GL_UNPACK_ROW_LENGTH, 0)
    end

implement upload_atlas(f, r, tex, x, y, w, h) =
    case+ f of
    | @FONT(s) => let
            val () = upload_rect(s.atlas, r, tex, airlock_int(x), airlock_int(y), w, h)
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

implement font_cff_gsubr_count(f) =
    case+ f of
    | @FONT(s) => let
            val n = sfnt_cff_gsubr_count(s.file, s.cff_ctx)
        in
            fold@(f);
            n
        end

implement font_cff_gsubr_window(f, idx) =
    case+ f of
    | @FONT(s) => let
            val res = sfnt_cff_gsubr_window(s.file, s.cff_ctx, idx)
        in
            fold@(f);
            res
        end

implement font_cff_lsubr_count(f, gid) =
    case+ f of
    | @FONT(s) => let
            val n = sfnt_cff_lsubr_count(s.file, s.cff_ctx, gid)
        in
            fold@(f);
            n
        end

implement font_cff_lsubr_window(f, gid, idx) =
    case+ f of
    | @FONT(s) => let
            val res = sfnt_cff_lsubr_window(s.file, s.cff_ctx, gid, idx)
        in
            fold@(f);
            res
        end

implement font_cff_stk_get(f, i) =
    case+ f of
    | @FONT(s) => let
            val v = bufn_get32(s.cff_stk, i)
        in
            fold@(f);
            v
        end

implement font_cff_stk_set(f, i, v) =
    case+ f of
    | @FONT(s) => let
            val () = bufn_set32(s.cff_stk, i, v)
        in
            fold@(f)
        end
