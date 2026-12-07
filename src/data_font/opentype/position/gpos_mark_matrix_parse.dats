#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "data_font/opentype/position/gpos_mark_matrix_work.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"

(* The target rows are the classes' attachment offsets of every target glyph: a product of two
   uint16 the type cannot bound, so its count and floor stay plain (tested in the array's reader). *)
fun targets{kind:int}{n,m,a,g:nat | m <= n}(
    b: !BufN(n),
    info: GposMarkInfoOf(m, a, g),
    domain: GposMarkMatrixDomain(kind),
    marks: OtAnchorCache(a, a)
): GposMarkMatrixBoundRead(kind, m) = let
    val count = imul(info.classes, info.targets.total)
in
    case+ gpos_attachment_anchors{n,m,g}(b, info.targetArray, count, iadd(2, imul(count, 2))) of
    | ~AnchorCacheRejected(e) => let
            val () = ot_anchor_cache_dispose(marks)
        in
            MarkMatrixBoundRejected(e)
        end
    | ~AnchorCacheAccepted(cache) =>
        MarkMatrixBoundAccepted(GposMarkMatrixAt(domain, info, marks, cache))
end

(* The mark rows are the mark coverage's glyphs: one check at parse links the cache to the coverage total. *)
fun marks_of{kind:int}{n,m,a,g:nat | m <= n}(
    b: !BufN(n),
    info: GposMarkInfoOf(m, a, g),
    domain: GposMarkMatrixDomain(kind)
): GposMarkMatrixBoundRead(kind, m) = let
    val array = info.markArray
in
    case+ gpos_mark_anchors{n,m,a}(b, array, info.marks.total) of
    | ~AnchorCacheRejected(e) => MarkMatrixBoundRejected(e)
    | ~AnchorCacheAccepted(cache) =>
        if ot_anchor_cache_count(cache) = info.marks.total then
            targets(b, info, domain, cache)
        else let
            val () = ot_anchor_cache_dispose(cache)
        in
            MarkMatrixBoundRejected(ot_error(OtReference(), array))
        end
end

fun parse_at{kind:int}{n,m,o,l:nat | m <= n; o + l <= m; m <= SZ_MAX}(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    glyphs: int,
    domain: GposMarkMatrixDomain(kind)
): GposMarkMatrixBoundRead(kind, m) =
    case+ gpos_mark_matrix_header(b, image, s, glyphs) of
    | ~MarkMatrixHeaderRejected(e) => MarkMatrixBoundRejected(e)
    | ~MarkMatrixHeaderAccepted(info) => marks_of(b, info, domain)

implement gpos_mark_matrix_parse_bound{kind}{nb}(b, s0, glyphs, domain) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        parse_at(b, bufn_capacity(b), s, glyphs, domain)
    else
        MarkMatrixBoundRejected(ot_error(OtBounds(), s0))
end
