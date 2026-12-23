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
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_info.sats"

fn missing():<> GsubLigatureResult = @{matched = false, glyph = 0, components = 0}

fn stopped(status: GsubLigatureMatchStatus):<> GsubLigatureMatch =
    @{status = status, result = missing()}

(* Reads input[s+i], i < n, inside the c glyphs: s+i+n <= c; the rule holds its components
   (4 + 2*(i+n) <= length), so each is a proven read. *)
fun components
    {nb,o,l,n,i,s,c:nat |
        o + l <= nb;
        o + l <= SZ_MAX;
        4 + 2 * (i + n) <= l;
        s + i + n <= c;
        s + i + n <= SZ_MAX
    }
    .<n>.
(
    n: int(n),
    b: !BufN(nb),
    sp: OtSpanAt(o, l),
    input: !arrayptr(natLte(65535), c),
    start: int(s),
    i: int(i),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureMatchStatus =
    if n = 0 then
        LigatureHit()
    else if not(ot_layout_charge(remaining, 1)) then
        LigatureBudget()
    else if ot_u16_at(b, sp, 4 + 2 * i) <> arrayptr_get_at<natLte(65535)>(input, i2sz(start + i))
    then
        LigatureMiss()
    else
        components(n - 1, b, sp, input, start, i + 1, remaining)

(* The result of one rule: its components are read only when they fit the column (s + size <= k); a hit carries
   the glyph read at 0, inside the header the rule holds. *)
fn rule_try{nb,o,l,c,k,s:nat | o + l <= nb; o + l <= SZ_MAX; s < k; k <= c; k <= SZ_MAX}(
    b: !BufN(nb),
    span: OtSpanAt(o, l),
    input: !arrayptr(natLte(65535), c),
    count: int(k),
    start: int(s),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureMatch = let
    val rule = gsub_ligature_rule_open(b, span)
    val size = rule.size
in
    if not(rule.held) then
        stopped(LigatureRuleOutside())
    else if size > count - start then
        stopped(LigatureMiss())
    else let
        val status = components(size - 1, b, rule.span, input, start + 1, 0, remaining)
    in
        case+ status of
        | LigatureHit() => @{
                status = LigatureHit(),
                result = @{matched = true, glyph = ot_u16_at(b, rule.span, 0), components = size}
            }
        | LigatureMiss() => stopped(status)
        | LigatureBudget() => stopped(status)
        | LigatureTableOutside() => stopped(status)
        | LigatureOffsetOutside() => stopped(status)
        | LigatureRuleOutside() => stopped(status)
    end
end

(* The rule of the step with left still to take is rc - left: font preference order. *)
fun rules
    {nb,o,l,rc,n:nat | o + l <= nb; o + l <= SZ_MAX; rc <= 65535; 2 + 2 * rc <= l; n <= rc}
    {c,k,s:nat | s < k; k <= c; k <= SZ_MAX}
    .<n>.
(
    left: int(n),
    b: !BufN(nb),
    set: OtSpanAt(o, l),
    rc: int(rc),
    input: !arrayptr(natLte(65535), c),
    count: int(k),
    start: int(s),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureMatch =
    if left = 0 then
        stopped(LigatureMiss())
    else if not(ot_layout_charge(remaining, 1)) then
        stopped(LigatureBudget())
    else let
        val child = gsub_ligature_rule_at(b, set, rc, rc - left)
    in
        case+ child.kind of
        | ChildMissing() => stopped(LigatureOffsetOutside())
        | ChildInvalid() => stopped(LigatureOffsetOutside())
        | ChildPresent() => let
                val r = rule_try(b, child.span, input, count, start, remaining)
            in
                case+ r.status of
                | LigatureMiss() => rules(left - 1, b, set, rc, input, count, start, remaining)
                | LigatureHit() => r
                | LigatureBudget() => r
                | LigatureTableOutside() => r
                | LigatureOffsetOutside() => r
                | LigatureRuleOutside() => r
            end
    end

(* The slot of the first glyph is a set: the coverage total is the set count. *)
fn looked{nb,c,k,s,m:nat | s < k; k <= c; k <= SZ_MAX; m <= nb}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    input: !arrayptr(natLte(65535), c),
    count: int(k),
    start: int(s),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureMatch = let
    val slot = ot_coverage_slot_bound{nb,m}(
        b,
        info.coverage,
        arrayptr_get_at<natLte(65535)>(input, i2sz(start))
    )
in
    if not(slot.found) then
        stopped(LigatureMiss())
    else let
        val set = gsub_ligature_set_open(b, gsub_ligature_set_at(b, info, slot.at))
    in
        if set.held then
            rules(set.count, b, set.span, set.count, input, count, start, remaining)
        else
            stopped(LigatureTableOutside())
    end
end

implement gsub_ligature_info_query_in{nb,c,m}{k,s}(b, info, input, count, start, remaining) =
    looked(b, info, input, count, start, remaining)
