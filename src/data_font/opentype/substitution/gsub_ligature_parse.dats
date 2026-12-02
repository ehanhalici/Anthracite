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
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"

(* The set count and the coverage total are the one number, checked once before the table is bound. *)
fun accepted{n:nat}(b: !BufN(n), info: GsubLigatureInfoOf(n)): GsubLigatureBoundRead(n) = let
    var remaining: int = OT_WORK_BUDGET
in
    case+ gsub_ligatures_validate_in{n,n}(b, info, remaining) of
    | ~Some_vt(e) => LigaturesBoundRejected(e)
    | ~None_vt() => let
            val cached: GsubLigatureInfoOf(n) = @{
                image = info.image,
                span = info.span,
                head = info.head,
                coverage = info.coverage,
                count = info.count,
                glyphs = info.glyphs,
                maximum = gsub_ligature_maximum_in{n,n}(b, info)
            }
        in
            LigaturesBoundAccepted(cached)
        end
end

(* The coverage is bound to the image once, here; every later read of it is a proven one. *)
fun bind{n,o,l,c,t:nat | o + l <= n; o + l <= SZ_MAX; 6 + 2 * c <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    c: OtCoverageInfoOf(t),
    glyphs: int,
    count: int(c)
): GsubLigatureBoundRead(n) =
    case+ ot_coverage_bind(bufn_capacity(b), c) of
    | ~None_vt() => LigaturesBoundRejected(ot_error(OtBounds(), s))
    | ~Some_vt(cb) =>
        if count != c.total then
            LigaturesBoundRejected(ot_error(OtCoverageIndex(), s))
        else
            accepted(
                b,
                @{
                    image = bufn_capacity(b),
                    span = s,
                    head = 6,
                    coverage = cb,
                    count = count,
                    glyphs = glyphs,
                    maximum = 0
                }
            )

fun covered{n,o,l,c:nat | o + l <= n; o + l <= SZ_MAX; 6 + 2 * c <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int,
    count: int(c)
): GsubLigatureBoundRead(n) = let
    val child = ot_child_n{n,o,l}(s, ot_u16n(b, s, 2), 6 + 2 * count)
in
    case+ child.kind of
    | ChildMissing() => LigaturesBoundRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => LigaturesBoundRejected(ot_error(OtBounds(), s))
    | ChildPresent() =>
        case+ ot_coverage_parse_n(b, child.span, glyphs) of
        | ~CoverageRejected(e) => LigaturesBoundRejected(e)
        | ~CoverageAccepted(c) => bind(b, s, c, glyphs, count)
end

fun parse_at{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int
): GsubLigatureBoundRead(n) =
    if s.length < 6 then
        LigaturesBoundRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        LigaturesBoundRejected(ot_error(OtGlyphDomain(), s))
    else if ot_u16n(b, s, 0) != 1 then
        LigaturesBoundRejected(ot_error(OtFormat(), s))
    else let
        val count = ot_u16n(b, s, 4)
    in
        if 6 + 2 * count > s.length then
            LigaturesBoundRejected(ot_error(OtBounds(), s))
        else
            covered(b, s, glyphs, count)
    end

fun parse_in{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): GsubLigatureBoundRead(n) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        parse_at(b, s, glyphs)
    else
        LigaturesBoundRejected(ot_error(OtBounds(), s0))
end

implement gsub_ligatures_parse_bound(b, s, glyphs) = parse_in(b, s, glyphs)

implement gsub_ligatures_parse(b, s, glyphs) =
    case+ parse_in(b, s, glyphs) of
    | ~LigaturesBoundRejected(e) => LigaturesRejected(e)
    | ~LigaturesBoundAccepted(info) => LigaturesAccepted(GsubLigatures(info))
