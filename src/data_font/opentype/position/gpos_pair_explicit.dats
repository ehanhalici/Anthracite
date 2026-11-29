#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_sets.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

fun ingest{bn,n:nat}(
    b: !BufN(bn),
    s: OtSpan,
    info: GposPairInfoOf(n),
    cache: GposPairSets(n, n),
    total: int
): GposPairRead =
    case+ nat_ix(total) of
    | ~Some_vt(m) => gpos_pair_set_ingest(b, info, cache, m)
    | ~None_vt() => let
            val () = println!("event=gpos_pair status=rejected reason=negative_value_total")
            val () = gpos_pair_sets_dispose(cache)
        in
            PairRejected(ot_error(OtBounds(), s))
        end

fun sets{bn,o,l,t:nat | o + l <= bn}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    c: OtCoverageInfoOf(t),
    f: GposPairFormat,
    glyphs: Nat,
    count: int
): GposPairRead =
    case+ nat_ix(count) of
    | ~None_vt() => let
            val () = println!("event=gpos_pair status=rejected reason=negative_set_count")
        in
            PairRejected(ot_error(OtBounds(), s))
        end
    | ~Some_vt(k) =>
        if c.total = k then (
            case+ gpos_pair_sets_read(b, s, k, f, glyphs) of
            | ~PairSetsRejected(e) => PairRejected(e)
            | ~PairSetsAccepted(cache, total) =>
                ingest(b, s, gpos_pair_info(s, c, f, glyphs), cache, total)
        ) else
            PairRejected(ot_error(OtCoverageIndex(), s))

implement gpos_pair_explicit{n,o,l}(b, s, glyphs, f) = let
    val count = ot_u16n(b, s, 8)
in
    if not(ot_rows_fit(s, 10, count, 2)) then
        PairRejected(ot_error(OtBounds(), s))
    else
        case+ gpos_pair_coverage(b, s, iadd(10, imul(count, 2)), glyphs) of
        | ~CoverageRejected(e) => PairRejected(e)
        | ~CoverageAccepted(c) => sets(b, s, c, f, glyphs, count)
end
