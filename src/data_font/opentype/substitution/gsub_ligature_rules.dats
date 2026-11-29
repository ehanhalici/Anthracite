#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/tables/opentype_glyphs.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"

fun rule_in{nb,o,l:nat | o + l <= nb}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    glyphs: int,
    remaining: &int >> _
): Option_vt(OtError) =
    if s.length < 4 then
        Some_vt(ot_error(OtBounds(), s))
    else let
        val count = ot_u16n(b, s, 2)
    in
        if count = 0 then
            Some_vt(ot_error(OtFormat(), s))
        else if 4 + 2 * (count - 1) > s.length then
            Some_vt(ot_error(OtBounds(), s))
        else if not(ot_layout_charge(remaining, count)) then
            Some_vt(ot_error(OtCapacity(), s))
        else if ige(ot_u16n(b, s, 0), glyphs)
            orelse not(ot_glyph_array_valid_n(b, s, 4, count - 1, glyphs))
        then
            Some_vt(ot_error(OtGlyphDomain(), s))
        else
            None_vt()
    end

fun rule{nb:nat}(
    b: !BufN(nb),
    child: OtSpan,
    glyphs: int,
    remaining: &int >> _
): Option_vt(OtError) = let
    val s = ot_span_lift(child)
in
    if ot_span_in(bufn_len(b), s) then
        rule_in(b, s, glyphs, remaining)
    else
        Some_vt(ot_error(OtBounds(), child))
end

fun rules{nb,n:nat} .<n>. (
    n: int(n),
    b: !BufN(nb),
    s: OtSpan,
    glyphs: int,
    remaining: &int >> _,
    i: int
): Option_vt(OtError) =
    if n = 0 then
        None_vt()
    else let
        val child = gsub_ligature_rule_in(b, s, i)
    in
        case+ child.kind of
        | ChildMissing() => Some_vt(ot_error(OtBounds(), s))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), s))
        | ChildPresent() =>
            case+ rule(b, child.span, glyphs, remaining) of
            | ~Some_vt(e) => Some_vt(e)
            | ~None_vt() => rules(n - 1, b, s, glyphs, remaining, iadd(i, 1))
    end

fun set_in{nb,o,l:nat | o + l <= nb}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    glyphs: int,
    remaining: &int >> _
): Option_vt(OtError) =
    if s.length < 2 then
        Some_vt(ot_error(OtBounds(), s))
    else let
        val count = ot_u16n(b, s, 0)
    in
        if 2 + 2 * count > s.length then
            Some_vt(ot_error(OtBounds(), s))
        else if not(ot_layout_charge(remaining, iadd(count, 1))) then
            Some_vt(ot_error(OtCapacity(), s))
        else
            rules(count, b, s, glyphs, remaining, 0)
    end

fun set{nb:nat}(
    b: !BufN(nb),
    child: OtSpan,
    glyphs: int,
    remaining: &int >> _
): Option_vt(OtError) = let
    val s = ot_span_lift(child)
in
    if ot_span_in(bufn_len(b), s) then
        set_in(b, s, glyphs, remaining)
    else
        Some_vt(ot_error(OtBounds(), child))
end

fun sets{nb,n,m:nat | m <= nb} .<n>. (
    n: int(n),
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    remaining: &int >> _,
    i: int
): Option_vt(OtError) =
    if n = 0 then
        None_vt()
    else let
        val child = gsub_ligature_set_in(b, info, i)
    in
        case+ child.kind of
        | ChildMissing() => Some_vt(ot_error(OtBounds(), info.span))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), info.span))
        | ChildPresent() =>
            case+ set(b, child.span, info.glyphs, remaining) of
            | ~Some_vt(e) => Some_vt(e)
            | ~None_vt() => sets(n - 1, b, info, remaining, iadd(i, 1))
    end

implement gsub_ligatures_validate_in{n,m}(b, info, remaining) =
    if not(ot_layout_charge(remaining, info.count)) then
        Some_vt(ot_error(OtCapacity(), info.span))
    else (* Once per table: the Option_vt cost of nat_ix is paid here, not per glyph. *) (
        case+ nat_ix(info.count) of
        | ~Some_vt(n) => sets(n, b, info, remaining, 0)
        | ~None_vt() => let
                val () = println!("event=ligature_rules status=rejected reason=negative_set_count")
            in
                Some_vt(ot_error(OtBounds(), info.span))
            end
    )

(* A subtable bound to more bytes than the image holds is rejected as out of bounds, never read. *)
fun validated{n,m:nat}(
    b: !BufN(n),
    info: GsubLigatureInfoOf(m),
    remaining: &int >> _
): Option_vt(OtError) =
    if info.image <= bufn_capacity(b) then
        gsub_ligatures_validate_in{n,m}(b, info, remaining)
    else
        Some_vt(ot_error(OtBounds(), info.span))

implement gsub_ligatures_validate(b, info, remaining) = let
    val () = buf_index_borrow(b)
    val r = validated(b, info, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end
