#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"

datatype SingleKind =
      KindUniform
    | KindIndexed

fun values{t,k,bn,o,l,a,fl,z:nat | o + l <= bn; o + l <= SZ_MAX; a <= fl; fl <= l}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    c: OtCoverageBoundOf(bn, t),
    f: OtValueFormatOf(z),
    at: int(a),
    cached: int(k),
    floor: int(fl),
    encoding: GposSingleEncoding(t, k),
    glyphs: Nat
): GposSingleRead =
    case+ ot_value_cache_read_at(b, s, at, cached, f, floor) of
    | ~ValueCacheRejected(e) => PositionSingleRejected(e)
    | ~ValueCacheAccepted(cache) => PositionSingleAccepted(GposSingle(
            @{image = bufn_capacity(b), coverage = c, encoding = encoding, glyphs = glyphs},
            cache
        ))

(* An indexed table has one row per covered glyph; a format of no bytes has the one (empty) row. *)
fun indexed{t,k,bn,o,l,a,fl,z:nat | o + l <= bn; o + l <= SZ_MAX; a <= fl; fl <= l}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    c: OtCoverageBoundOf(bn, t),
    f: OtValueFormatOf(z),
    at: int(a),
    count: int(k),
    floor: int(fl),
    glyphs: Nat
): GposSingleRead =
    if c.total = count then (
        if f.size = 0 then
            values(b, s, c, f, at, 1, floor, PositionUniform(), glyphs)
        else
            values(b, s, c, f, at, count, floor, PositionIndexed(), glyphs)
    ) else
        PositionSingleRejected(ot_error(OtCoverageIndex(), s))

fun covered{t,k,bn,o,l,a,fl,z:nat | o + l <= bn; o + l <= SZ_MAX; a <= fl; fl <= l}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    c: OtCoverageBoundOf(bn, t),
    f: OtValueFormatOf(z),
    at: int(a),
    count: int(k),
    floor: int(fl),
    encoding: SingleKind,
    glyphs: Nat
): GposSingleRead =
    case+ encoding of
    | KindUniform() => values(b, s, c, f, at, 1, floor, PositionUniform(), glyphs)
    | KindIndexed() => indexed(b, s, c, f, at, count, floor, glyphs)

fun bind{t,k,bn,o,l,a,fl,z:nat | o + l <= bn; o + l <= SZ_MAX; a <= fl; fl <= l}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    c0: OtCoverageInfoOf(t),
    f: OtValueFormatOf(z),
    at: int(a),
    count: int(k),
    floor: int(fl),
    encoding: SingleKind,
    glyphs: Nat
): GposSingleRead =
    case+ ot_coverage_bind(bufn_capacity(b), c0) of
    | ~None_vt() => PositionSingleRejected(ot_error(OtBounds(), s))
    | ~Some_vt(c) => covered(b, s, c, f, at, count, floor, encoding, glyphs)

(* The count rows of the format after the head end at the floor: the row total is the product of
   a uint16 count and a record of at most 16 bytes. *)
fun coverage{n,o,l,a,c,z:nat | o + l <= n; o + l <= SZ_MAX; 6 <= a; a <= l; c <= 65535; z <= 16}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: OtValueFormatOf(z),
    at: int(a),
    count: int(c),
    encoding: SingleKind
): GposSingleRead = let
    val (pf | rows) = arith_mul_bounded{65535,16}(count, f.size)
    prval () = mul_nat_nat_nat(pf)
    val floor = at + rows
in
    if floor > s.length then
        PositionSingleRejected(ot_error(OtBounds(), s))
    else let
        val target = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 2), floor)
    in
        case+ target.kind of
        | ChildMissing() => PositionSingleRejected(ot_error(OtBounds(), s))
        | ChildInvalid() => PositionSingleRejected(ot_error(OtBounds(), s))
        | ChildPresent() =>
            case+ ot_coverage_parse_n(b, target.span, glyphs) of
            | ~CoverageRejected(e) => PositionSingleRejected(e)
            | ~CoverageAccepted(c0) => bind(b, s, c0, f, at, count, floor, encoding, glyphs)
    end
end

fun format_of{n,o,l,z:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l; z <= 16}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: OtValueFormatOf(z)
): GposSingleRead =
    case+ ot_u16_at(b, s, 0) of
    | 1 => coverage(b, s, glyphs, f, 6, 1, KindUniform())
    | 2 =>
        if s.length < 8 then
            PositionSingleRejected(ot_error(OtBounds(), s))
        else
            coverage(b, s, glyphs, f, 8, ot_u16_at(b, s, 6), KindIndexed())
    | _ => PositionSingleRejected(ot_error(OtFormat(), s))

implement gpos_single_parse_n{n,o,l}(b, s, glyphs) = let
    val image = bufn_capacity(b) (* its type states n <= SZ_MAX *)
in
    if s.length < 6 then
        PositionSingleRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        PositionSingleRejected(ot_error(OtGlyphDomain(), s))
    else
        case+ nat_ix(glyphs) of
        | ~None_vt() => let
                val () = println!("event=gpos_single status=rejected reason=negative_glyphs")
            in
                PositionSingleRejected(ot_error(OtGlyphDomain(), s))
            end
        | ~Some_vt(g) =>
            case+ ot_value_format_word(ot_u16_at(b, s, 4)) of
            | ~ValueFormatRejected() => PositionSingleRejected(ot_error(OtFormat(), s))
            | ~ValueFormatAccepted(f) => format_of(b, s, g, f)
end

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): GposSingleRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        gpos_single_parse_n(b, s, glyphs)
    else
        PositionSingleRejected(ot_error(OtBounds(), s0))
end

implement gpos_single_parse(b, s, glyphs) = parse_bound(b, s, glyphs)
