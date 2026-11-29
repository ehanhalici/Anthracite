#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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

fun targets{kind:int}{bn,a,g:nat}(
    b: !BufN(bn),
    info: GposMarkInfoOf(a, g),
    domain: GposMarkMatrixDomain(kind),
    marks: OtAnchorCache(a, a)
): GposMarkMatrixRead(kind) = let
    val count = imul(info.classes, info.targetCount)
in
    case+ gpos_mark_anchors(
        b,
        info.targetArray,
        count,
        iadd(2, imul(count, 2)),
        AttachmentFields(),
        AnchorOptional()
    ) of
    | ~AnchorCacheRejected(e) => let
            val () = ot_anchor_cache_dispose(marks)
        in
            MarkMatrixRejected(e)
        end
    | ~AnchorCacheAccepted(cache) => MarkMatrixAccepted(GposMarkMatrix(domain, info, marks, cache))
end

(* The mark rows are the mark coverage's glyphs: one check at parse links the cache to the coverage total. *)
fun marks_of{kind:int}{bn,a,g:nat}(
    b: !BufN(bn),
    info: &GposMarkInfoOf(a, g),
    domain: GposMarkMatrixDomain(kind)
): GposMarkMatrixRead(kind) =
    case+ gpos_mark_anchors(
        b,
        info.markArray,
        info.markCount,
        iadd(2, imul(info.markCount, 4)),
        MarkRecordFields(),
        AnchorRequired()
    ) of
    | ~AnchorCacheRejected(e) => MarkMatrixRejected(e)
    | ~AnchorCacheAccepted(cache) =>
        if ot_anchor_cache_count(cache) = info.marks.total then
            targets(b, info, domain, cache)
        else let
            val () = ot_anchor_cache_dispose(cache)
        in
            MarkMatrixRejected(ot_error(OtReference(), info.markArray))
        end

implement gpos_mark_matrix_parse_n{kind}{n,o,l}(b, s, glyphs, domain) =
    case+ gpos_mark_matrix_header(b, s, glyphs) of
    | ~MarkMatrixHeaderRejected(e) => MarkMatrixRejected(e)
    | ~MarkMatrixHeaderAccepted(info) => let
            var i2: GposMarkMatrixInfo = info
        in
            marks_of(b, i2, domain)
        end

fun parse_bound{kind:int}{n:nat}(
    b: !BufN(n),
    s0: OtSpan,
    glyphs: int,
    domain: GposMarkMatrixDomain(kind)
): GposMarkMatrixRead(kind) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        gpos_mark_matrix_parse_n(b, s, glyphs, domain)
    else
        MarkMatrixRejected(ot_error(OtBounds(), s0))
end

implement gpos_mark_matrix_parse(b, s, glyphs, domain) = parse_bound(b, s, glyphs, domain)
