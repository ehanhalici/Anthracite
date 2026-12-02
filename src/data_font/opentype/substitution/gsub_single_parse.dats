#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "data_font/opentype/substitution/gsub_single_work.sats"

(* The word as a signed 16-bit number: the delta of the type. *)
fun signed16_of{r:nat | r <= 65535}(raw: int(r)): [d:int | ~32768 <= d; d <= 32767] int(d) =
    if raw >= 32768 then raw - 65536 else raw

(* The coverage is bound to the image once, here; every later read of it is a proven one. *)
fun bound{nb,t:nat}(b: !BufN(nb), c: OtCoverageInfoOf(t)): Option_vt(OtCoverageBoundOf(nb, t)) =
    ot_coverage_bind(bufn_capacity(b), c)

fun delta{nb,o,l:nat | o + l <= nb; o + l <= SZ_MAX; 6 <= l}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    c: OtCoverageInfo,
    glyphs: int
): GsubSingleBoundRead(nb) = let
    val d = signed16_of(ot_u16n(b, s, 4))
in
    case+ bound(b, c) of
    | ~None_vt() => SingleBoundRejected(ot_error(OtBounds(), s))
    | ~Some_vt(cb) =>
        if not(gsub_delta_valid{nb,nb}(b, cb, d, glyphs)) then
            SingleBoundRejected(ot_error(OtGlyphDomain(), s))
        else
            SingleBoundAccepted(@{
                span = s,
                head = 6,
                coverage = cb,
                encoding = GsubDelta(),
                delta = d,
                count = 0,
                glyphs = glyphs
            })
end

fun array{nb,o,l,c0:nat | o + l <= nb; o + l <= SZ_MAX; 6 + 2 * c0 <= l}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    c: OtCoverageInfo,
    glyphs: int,
    count: int(c0)
): GsubSingleBoundRead(nb) =
    if ine(c.total, count) then
        SingleBoundRejected(ot_error(OtCoverageIndex(), s))
    else if not(gsub_array_valid(b, s, count, glyphs)) then
        SingleBoundRejected(ot_error(OtGlyphDomain(), s))
    else
        case+ bound(b, c) of
        | ~None_vt() => SingleBoundRejected(ot_error(OtBounds(), s))
        | ~Some_vt(cb) => SingleBoundAccepted(@{
                span = s,
                head = 6,
                coverage = cb,
                encoding = GsubArray(),
                delta = 0,
                count = count,
                glyphs = glyphs
            })

fun covered_delta{nb,o,l:nat | o + l <= nb; o + l <= SZ_MAX; 6 <= l}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    child: OtChildOf(nb),
    glyphs: int
): GsubSingleBoundRead(nb) =
    case+ child.kind of
    | ChildMissing() => SingleBoundRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => SingleBoundRejected(ot_error(OtBounds(), s))
    | ChildPresent() => (
            case+ ot_coverage_parse_n(b, child.span, glyphs) of
            | ~CoverageRejected(e) => SingleBoundRejected(e)
            | ~CoverageAccepted(c) => delta(b, s, c, glyphs)
        )

fun covered_array{nb,o,l,c0:nat | o + l <= nb; o + l <= SZ_MAX; 6 + 2 * c0 <= l}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    child: OtChildOf(nb),
    glyphs: int,
    count: int(c0)
): GsubSingleBoundRead(nb) =
    case+ child.kind of
    | ChildMissing() => SingleBoundRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => SingleBoundRejected(ot_error(OtBounds(), s))
    | ChildPresent() => (
            case+ ot_coverage_parse_n(b, child.span, glyphs) of
            | ~CoverageRejected(e) => SingleBoundRejected(e)
            | ~CoverageAccepted(c) => array(b, s, c, glyphs, count)
        )

fun format_of{nb,o,l:nat | o + l <= nb; o + l <= SZ_MAX; 6 <= l}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    glyphs: int
): GsubSingleBoundRead(nb) =
    case+ ot_u16n(b, s, 0) of
    | 1 => covered_delta(b, s, ot_child_n{nb,o,l}(s, ot_u16n(b, s, 2), 6), glyphs)
    | 2 => let
            val count = ot_u16n(b, s, 4)
        in
            if 6 + 2 * count > s.length then
                SingleBoundRejected(ot_error(OtBounds(), s))
            else
                covered_array(
                    b,
                    s,
                    ot_child_n{nb,o,l}(s, ot_u16n(b, s, 2), 6 + 2 * count),
                    glyphs,
                    count
                )
        end
    | _ => SingleBoundRejected(ot_error(OtFormat(), s))

fun parse_at{nb,o,l:nat | o + l <= nb; o + l <= SZ_MAX}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    glyphs: int
): GsubSingleBoundRead(nb) =
    if s.length < 6 then
        SingleBoundRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        SingleBoundRejected(ot_error(OtGlyphDomain(), s))
    else
        format_of(b, s, glyphs)

fun parse_in{nb:nat}(b: !BufN(nb), s0: OtSpan, glyphs: int): GsubSingleBoundRead(nb) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        parse_at(b, s, glyphs)
    else
        SingleBoundRejected(ot_error(OtBounds(), s0))
end

implement gsub_single_parse_bound(b, s, glyphs) = parse_in(b, s, glyphs)

(* The box carries the image length the subtable was bound to. *)
implement gsub_single_parse(b, s, glyphs) =
    case+ parse_in(b, s, glyphs) of
    | ~SingleBoundRejected(e) => SingleRejected(e)
    | ~SingleBoundAccepted(info) => SingleAccepted(GsubSingle(bufn_capacity(b), info))
