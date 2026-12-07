#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_sets.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

(* The coverage total is the set count: each covered glyph has one PairSet. *)
fun sets
    {bn,m,o,l,t,c,x,y:nat |
        m <= bn;
        m <= SZ_MAX;
        o + l <= bn;
        o + l <= SZ_MAX;
        c <= 65535;
        10 + 2 * c <= l;
        x <= 16;
        y <= 16
    }
(
    b: !BufN(bn),
    image: int(m),
    s: OtSpanAt(o, l),
    cov: OtCoverageBoundOf(m, t),
    f: GposPairFormatOf(x, y),
    glyphs: Nat,
    count: int(c)
): GposPairBoundRead(m) =
    if cov.total = count then (
        case+ gpos_pair_sets_read(b, s, count, f, glyphs) of
        | ~PairSetsRejected(e) => PairBoundRejected(e)
        | ~PairSetsAccepted(cache, total) =>
            gpos_pair_set_ingest(b, image, gpos_pair_info(image, s, cov, f, glyphs), cache, total)
    ) else
        PairBoundRejected(ot_error(OtCoverageIndex(), s))

(* The offsets of the PairSets (two bytes each after the ten-byte head) end at the floor. *)
implement gpos_pair_explicit{n,m,o,l,x,y}(b, image, s, glyphs, f) = let
    val count = ot_u16n(b, s, 8)
    val floor = 10 + count * 2
in
    if floor > s.length then
        PairBoundRejected(ot_error(OtBounds(), s))
    else
        case+ gpos_pair_coverage(b, s, floor, glyphs) of
        | ~CoverageRejected(e) => PairBoundRejected(e)
        | ~CoverageAccepted(c) => (
                case+ ot_coverage_bind(image, c) of
                | ~None_vt() => PairBoundRejected(ot_error(OtBounds(), s))
                | ~Some_vt(cb) => sets(b, image, s, cb, f, glyphs, count)
            )
end
