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
staload "data_font/opentype/tables/opentype_glyphs.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"

fn rule_in{nb,o,l:nat | o + l <= nb; o + l <= SZ_MAX}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    glyphs: OtGlyphCount,
    remaining: &WorkLeft >> WorkLeft,
    maximum: &natLte(65535) >> natLte(65535)
):<1> Option_vt(OtError) =
    if s.length < 4 then
        Some_vt(ot_error(OtBounds(), s))
    else let
        val count = ot_u16_at(b, s, 2)
    in
        if count = 0 then
            Some_vt(ot_error(OtFormat(), s))
        else if 4 + 2 * (count - 1) > s.length then
            Some_vt(ot_error(OtBounds(), s))
        else if not(ot_layout_charge(remaining, count)) then
            Some_vt(ot_error(OtCapacity(), s))
        else if ot_u16_at(b, s, 0) >= glyphs
            orelse not(ot_glyph_array_valid_n(b, s, 4, count - 1, glyphs))
        then
            Some_vt(ot_error(OtGlyphDomain(), s))
        else let
            val () = maximum := max(maximum, count)
        in
            None_vt()
        end
    end

(* The i-th of the n rules left of the c of a set (i + n = c). *)
fun rules
    {nb,o,l,c,n,i:nat | o + l <= nb; o + l <= SZ_MAX; c <= 65535; 2 + 2 * c <= l; i + n == c}
    .<n>.
(
    n: int(n),
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    count: int(c),
    glyphs: OtGlyphCount,
    remaining: &WorkLeft >> WorkLeft,
    maximum: &natLte(65535) >> natLte(65535),
    i: int(i)
):<1> Option_vt(OtError) =
    if n = 0 then
        None_vt()
    else let
        val child = gsub_ligature_rule_at(b, s, count, i)
    in
        case+ child.kind of
        | ChildMissing() => Some_vt(ot_error(OtBounds(), s))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), s))
        | ChildPresent() =>
            case+ rule_in(b, child.span, glyphs, remaining, maximum) of
            | ~Some_vt(e) => Some_vt(e)
            | ~None_vt() => rules(n - 1, b, s, count, glyphs, remaining, maximum, i + 1)
    end

fn set_in{nb,o,l:nat | o + l <= nb; o + l <= SZ_MAX}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    glyphs: OtGlyphCount,
    remaining: &WorkLeft >> WorkLeft,
    maximum: &natLte(65535) >> natLte(65535)
):<1> Option_vt(OtError) =
    if s.length < 2 then
        Some_vt(ot_error(OtBounds(), s))
    else let
        val count = ot_u16_at(b, s, 0)
    in
        if 2 + 2 * count > s.length then
            Some_vt(ot_error(OtBounds(), s))
        else if not(ot_layout_charge(remaining, count + 1)) then
            Some_vt(ot_error(OtCapacity(), s))
        else
            rules(count, b, s, count, glyphs, remaining, maximum, 0)
    end

fn set{nb:nat}(
    b: !BufN(nb),
    child: OtSpan,
    glyphs: OtGlyphCount,
    remaining: &WorkLeft >> WorkLeft,
    maximum: &natLte(65535) >> natLte(65535)
):<1> Option_vt(OtError) = let
    val s = ot_span_lift(child)
in
    if ot_span_in(bufn_len(b), s) then
        set_in(b, s, glyphs, remaining, maximum)
    else
        Some_vt(ot_error(OtBounds(), child))
end

fun sets{nb,n,i,m,c:nat | m <= nb; i + n == c} .<n>. (
    n: int(n),
    b: !BufN(nb),
    info: GsubLigatureInfoAt(m, c),
    remaining: &WorkLeft >> WorkLeft,
    maximum: &natLte(65535) >> natLte(65535),
    i: int(i)
):<1> Option_vt(OtError) =
    if n = 0 then
        None_vt()
    else let
        val child = gsub_ligature_set_at(b, info, i)
    in
        case+ child.kind of
        | ChildMissing() => Some_vt(ot_error(OtBounds(), info.span))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), info.span))
        | ChildPresent() =>
            case+ set(b, child.span, info.glyphs, remaining, maximum) of
            | ~Some_vt(e) => Some_vt(e)
            | ~None_vt() => sets(n - 1, b, info, remaining, maximum, i + 1)
    end

(* The set count is a size of the image (at most SZ_MAX bytes), the one fact the walk needs. *)
implement gsub_ligatures_validate_in{n,m}(b, info, remaining, maximum) = let
    val capacity = bufn_capacity(b)
in
    if not(ot_layout_charge(remaining, info.count)) then
        Some_vt(ot_error(OtCapacity(), info.span))
    else
        sets(info.count, b, info, remaining, maximum, 0)
end
