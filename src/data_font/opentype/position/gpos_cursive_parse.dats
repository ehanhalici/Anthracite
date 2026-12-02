#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_cursive_work.sats"

(* The entry and exit anchor of every covered glyph: the count rows after the head end at the floor,
   inside the subtable, and the coverage total is the count. *)
fun anchors{n,o,l,t,c,f:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; f <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    c: OtCoverageBoundOf(n, t),
    count: int(c),
    floor: int(f),
    glyphs: Nat
): GposCursiveRead =
    if c.total = count then let
        var fields: Buf = gpos_cursive_fields(count)
        val read = ot_anchor_cache_read_at(b, s, fields, floor, AnchorOptional())
        val () = buf_free(fields)
    in
        case+ read of
        | ~AnchorCacheRejected(e) => CursiveRejected(e)
        | ~AnchorCacheAccepted(cache) =>
            if ot_anchor_cache_count(cache) = c.total + c.total then
                CursiveAccepted(GposCursive(bufn_capacity(b), c, glyphs, cache))
            else let
                val () = ot_anchor_cache_dispose(cache)
            in
                CursiveRejected(ot_error(OtReference(), s))
            end
    end else
        CursiveRejected(ot_error(OtCoverageIndex(), s))

fun coverage{n,o,l,c,f:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l; c <= 65535; f <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    floor: int(f),
    glyphs: Nat
): GposCursiveRead = let
    val child = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 2), floor)
in
    case+ child.kind of
    | ChildMissing() => CursiveRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => CursiveRejected(ot_error(OtBounds(), s))
    | ChildPresent() =>
        case+ ot_coverage_parse_n(b, child.span, glyphs) of
        | ~CoverageRejected(e) => CursiveRejected(e)
        | ~CoverageAccepted(c0) => (
                case+ ot_coverage_bind(bufn_capacity(b), c0) of
                | ~None_vt() => CursiveRejected(ot_error(OtBounds(), s))
                | ~Some_vt(c) => anchors(b, s, c, count, floor, glyphs)
            )
end

(* The count rows of 4 bytes after the 6-byte head end at the floor, inside the subtable. *)
fun rows{n,o,l,c:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l; c <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    glyphs: Nat
): GposCursiveRead = let
    val floor = 6 + 4 * count
in
    if floor <= s.length then
        coverage(b, s, count, floor, glyphs)
    else
        CursiveRejected(ot_error(OtBounds(), s))
end

implement gpos_cursive_parse_n{n,o,l}(b, s, glyphs) = let
    val image = bufn_capacity(b) (* its type states n <= SZ_MAX *)
in
    if s.length < 6 then
        CursiveRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        CursiveRejected(ot_error(OtGlyphDomain(), s))
    else if ot_u16_at(b, s, 0) != 1 then
        CursiveRejected(ot_error(OtFormat(), s))
    else
        case+ nat_ix(glyphs) of
        | ~None_vt() => let
                val () = println!("event=gpos_cursive status=rejected reason=negative_glyphs")
            in
                CursiveRejected(ot_error(OtGlyphDomain(), s))
            end
        | ~Some_vt(g) => rows(b, s, ot_u16_at(b, s, 4), g)
end

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): GposCursiveRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        gpos_cursive_parse_n(b, s, glyphs)
    else
        CursiveRejected(ot_error(OtBounds(), s0))
end

implement gpos_cursive_parse(b, s, glyphs) = parse_bound(b, s, glyphs)
