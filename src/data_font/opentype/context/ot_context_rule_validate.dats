#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_glyphs.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_pattern.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

fun position_valid{kind:int}(domain: OtLayoutDomain(kind), position: int, count: int): bool =
    case+ domain of
    | OtSubstitution() => true (* Multiple may grow the matched input before this action. *)
    | OtPositioning() => ilt(position, count)

fun actions{n,o,l,m:nat | o + l <= n}{kind:int} .<m>. (
    m: int(m),
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    p: OtContextPattern,
    lookups: int,
    domain: OtLayoutDomain(kind),
    i: int
): bool =
    if m = 0 then
        true
    else let
        val at = iadd(p.actionsAt, imul(i, 4))
        val pw = ot_u16_row(b, sp, at)
        and lw = ot_u16_row(b, sp, iadd(at, 2))
    in
        if not(pw.ok) then
            false
        else if not(lw.ok) then
            false
        else if not(position_valid(domain, pw.value, p.inputCount)) orelse ige(lw.value, lookups)
        then
            false
        else
            actions(m - 1, b, sp, p, lookups, domain, iadd(i, 1))
    end

fun atoms{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    p: OtContextPattern,
    glyphs: int,
    encoding: OtContextEncoding
): bool =
    case+ encoding of
    | ContextClasses() => true
    | ContextCoverages() => true
    | ContextGlyphs() =>
        ot_glyph_array_valid_in(b, sp, p.backAt, p.backCount, glyphs)
            andalso ot_glyph_array_valid_in(b, sp, p.inputAt, isub(p.inputCount, 1), glyphs)
            andalso ot_glyph_array_valid_in(b, sp, p.lookAt, p.lookCount, glyphs)

fun checked{kind:int}{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    p: OtContextPattern,
    encoding: OtContextEncoding,
    glyphs: int,
    lookups: int,
    domain: OtLayoutDomain(kind)
): Option_vt(OtError) =
    if not(atoms(b, sp, p, glyphs, encoding)) then
        Some_vt(ot_error(OtGlyphDomain(), p.span))
    else let
        val n = p.actionCount
    in
        if not(actions(n, b, sp, p, lookups, domain, 0)) then
            Some_vt(ot_error(OtReference(), p.span))
        else
            None_vt()
    end

(* The pattern's stored span is bound to the image once per rule. *)
implement ot_context_rule_validate{kind}{n}(
    b,
    p,
    encoding,
    glyphs,
    lookups,
    domain,
    remaining
) = let
    val cost = iadd(iadd(iadd(p.backCount, p.inputCount), p.lookCount), p.actionCount)
    val sp = ot_span_lift(p.span)
in
    if not(ot_layout_charge(remaining, cost)) then
        Some_vt(ot_error(OtCapacity(), p.span))
    else if ot_span_in(bufn_len(b), sp) then
        checked(b, sp, p, encoding, glyphs, lookups, domain)
    else
        Some_vt(ot_error(OtBounds(), p.span))
end
