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
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"

fun accepted{kind:int}{n:nat}(
    b: !BufN(n),
    info: GsubSequenceInfoOf(n),
    domain: GsubSequenceDomain(kind),
    remaining: &int >> _
): GsubSequenceBoundRead(kind, n) =
    case+ gsub_sequences_validate_in{n,n}(b, info, domain, remaining) of
    | ~Some_vt(e) => SequencesBoundRejected(e)
    | ~None_vt() => SequencesBoundAccepted(info)

(* The coverage is bound to the image once, here; every later read of it is a proven one. The set
   count and the coverage total are the one number, checked once before the table is bound. *)
fun bind{kind:int}{n,o,l,c,t:nat | o + l <= n; o + l <= SZ_MAX; 6 + 2 * c <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    c: OtCoverageInfoOf(t),
    glyphs: int,
    count: int(c),
    domain: GsubSequenceDomain(kind),
    remaining: &int >> _
): GsubSequenceBoundRead(kind, n) =
    case+ ot_coverage_bind(bufn_capacity(b), c) of
    | ~None_vt() => SequencesBoundRejected(ot_error(OtBounds(), s))
    | ~Some_vt(cb) =>
        if count != c.total then
            SequencesBoundRejected(ot_error(OtCoverageIndex(), s))
        else
            accepted(
                b,
                @{
                    image = bufn_capacity(b),
                    span = s,
                    head = 6,
                    coverage = cb,
                    count = count,
                    glyphs = glyphs
                },
                domain,
                remaining
            )

fun covered{kind:int}{n,o,l,c:nat | o + l <= n; o + l <= SZ_MAX; 6 + 2 * c <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int,
    count: int(c),
    domain: GsubSequenceDomain(kind),
    remaining: &int >> _
): GsubSequenceBoundRead(kind, n) = let
    val child = ot_child_n{n,o,l}(s, ot_u16n(b, s, 2), 6 + 2 * count)
in
    case+ child.kind of
    | ChildMissing() => SequencesBoundRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => SequencesBoundRejected(ot_error(OtBounds(), s))
    | ChildPresent() =>
        case+ ot_coverage_parse_n(b, child.span, glyphs) of
        | ~CoverageRejected(e) => SequencesBoundRejected(e)
        | ~CoverageAccepted(c) => bind(b, s, c, glyphs, count, domain, remaining)
end

fun parse_at{kind:int}{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int,
    domain: GsubSequenceDomain(kind),
    remaining: &int >> _
): GsubSequenceBoundRead(kind, n) =
    if s.length < 6 then
        SequencesBoundRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        SequencesBoundRejected(ot_error(OtGlyphDomain(), s))
    else if ot_u16n(b, s, 0) != 1 then
        SequencesBoundRejected(ot_error(OtFormat(), s))
    else let
        val count = ot_u16n(b, s, 4)
    in
        if 6 + 2 * count > s.length then
            SequencesBoundRejected(ot_error(OtBounds(), s))
        else if not(ot_layout_charge(remaining, count + 1)) then
            SequencesBoundRejected(ot_error(OtCapacity(), s))
        else
            covered(b, s, glyphs, count, domain, remaining)
    end

fun parse_in{kind:int}{n:nat}(
    b: !BufN(n),
    s0: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind),
    remaining: &int >> _
): GsubSequenceBoundRead(kind, n) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        parse_at(b, s, glyphs, domain, remaining)
    else
        SequencesBoundRejected(ot_error(OtBounds(), s0))
end

implement gsub_sequences_parse_work(b, s, glyphs, domain, remaining) =
    parse_in(b, s, glyphs, domain, remaining)

implement gsub_sequences_parse_bound(b, s, glyphs, domain) = let
    var remaining: int = OT_WORK_BUDGET
in
    gsub_sequences_parse_work(b, s, glyphs, domain, remaining)
end

implement gsub_sequences_parse(b, s, glyphs, domain) =
    case+ gsub_sequences_parse_bound(b, s, glyphs, domain) of
    | ~SequencesBoundRejected(e) => SequencesRejected(e)
    | ~SequencesBoundAccepted(info) => SequencesAccepted(GsubSequences(info))
