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
#include "foundation/arith_strict.hats"

fn position_valid{kind:int}(
    domain: OtLayoutDomain(kind),
    position: natLte(65535),
    count: natLte(65535)
):<1> bool =
    case+ domain of
    | OtSubstitution() => true (* Multiple may grow the matched input before this action. *)
    | OtPositioning() => position < count

(* The i-th of the m action records left: the position at actionsAt + 4 * i, a lookup index. *)
fun actions
    {n,o,l,m,i,aa:nat | o + l <= n; o + l <= SZ_MAX; i + m <= 65535; aa <= 1048575}
    {kind:int}
    .<m>.
(
    m: int(m),
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    actionsAt: int(aa),
    inputCount: natLte(65535),
    lookups: natLte(65535),
    domain: OtLayoutDomain(kind),
    i: int(i)
):<1> bool =
    if m = 0 then
        true
    else let
        val at = actionsAt + 4 * i
        val pw = ot_u16_row(b, sp, at)
        and lw = ot_u16_row(b, sp, at + 2)
    in
        if not(pw.ok) then
            false
        else if not(lw.ok) then
            false
        else if not(position_valid(domain, pw.value, inputCount)) orelse lw.value >= lookups then
            false
        else
            actions(m - 1, b, sp, actionsAt, inputCount, lookups, domain, i + 1)
    end

fn atoms{n,m:nat | m <= n}(
    b: !BufN(n),
    p: OtContextPatternOf(m),
    glyphs: OtGlyphCount,
    encoding: OtContextEncoding
):<1> bool =
    case+ encoding of
    | ContextClasses() => true
    | ContextCoverages() => true
    | ContextGlyphs() =>
        (* A rule stores one word less than it matches; one that matches nothing is refused by the parse. *)
        if p.inputCount = 0 then
            false
        else
            ot_glyph_array_valid_n(b, p.span, p.backAt, p.backCount, glyphs)
                andalso ot_glyph_array_valid_n(b, p.span, p.inputAt, p.inputCount - 1, glyphs)
                andalso ot_glyph_array_valid_n(b, p.span, p.lookAt, p.lookCount, glyphs)

fn checked{kind:int}{n,m:nat | m <= n}(
    b: !BufN(n),
    p: OtContextPatternOf(m),
    encoding: OtContextEncoding,
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    domain: OtLayoutDomain(kind)
):<1> Option_vt(OtError) =
    if not(atoms{n,m}(b, p, glyphs, encoding)) then
        Some_vt(ot_error(OtGlyphDomain(), p.span))
    else let
        val n = p.actionCount
        and actionsAt = p.actionsAt
        and inputCount = p.inputCount
    in
        if not(actions(n, b, p.span, actionsAt, inputCount, lookups, domain, 0)) then
            Some_vt(ot_error(OtReference(), p.span))
        else
            None_vt()
    end

implement ot_context_rule_validate{kind}{n,m}(
    b,
    p,
    encoding,
    glyphs,
    lookups,
    domain,
    remaining
) = let
    val cost = p.backCount + p.inputCount + p.lookCount + p.actionCount
in
    if not(ot_layout_charge(remaining, cost)) then
        Some_vt(ot_error(OtCapacity(), p.span))
    else
        checked{kind}{n,m}(b, p, encoding, glyphs, lookups, domain)
end
