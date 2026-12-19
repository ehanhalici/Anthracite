#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/context/ot_context_pattern.sats"
staload "data_font/opentype/context/ot_context_work.sats"
#include "foundation/arith_strict.hats"

(* The i-th of the m rules left of a set of c offset words (i + m = c), each a proven read. *)
fun rules
    {n,o,l,m,i,c,im:nat |
        o + l <= n;
        o + l <= SZ_MAX;
        im <= n;
        c <= 65535;
        2 + 2 * c <= l;
        i + m == c
    }
    {kind:int}
    .<m>.
(
    m: int(m),
    b: !BufN(n),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    set: OtSpanAt(o, l),
    count: int(c),
    remaining: &WorkLeft >> WorkLeft,
    i: int(i)
):<1> Option_vt(OtError) =
    if m = 0 then
        None_vt()
    else let
        val child = ot_context_rule(b, set, count, i)
    in
        case+ child.kind of
        | ChildMissing() => Some_vt(ot_error(OtBounds(), set))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), set))
        | ChildPresent() =>
            case+ ot_context_rule_parse(b, child.span, info.mode) of
            | ~PatternRejected(e) => Some_vt(e)
            | ~PatternAccepted(p) =>
                case+ ot_context_rule_validate{kind}{n,n}(
                    b,
                    p,
                    info.encoding,
                    info.glyphs,
                    info.lookups,
                    domain,
                    remaining
                ) of
                | ~Some_vt(e) => Some_vt(e)
                | ~None_vt() => rules(m - 1, b, info, domain, set, count, remaining, i + 1)
    end

fn set{kind:int}{n,o,l,im:nat | o + l <= n; o + l <= SZ_MAX; im <= n}(
    b: !BufN(n),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    s: OtSpanAt(o, l),
    remaining: &WorkLeft >> WorkLeft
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
            rules(count, b, info, domain, s, count, remaining, 0)
    end

fun sets{m,i,n,o,l,im:nat | o + l <= n; o + l <= SZ_MAX; im <= n; i + m <= 65535}{kind:int} .<m>. (
    m: int(m),
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    remaining: &WorkLeft >> WorkLeft,
    i: int(i)
):<1> Option_vt(OtError) =
    if m = 0 then
        None_vt()
    else let
        val child = ot_context_set(b, sp, info, i)
    in
        case+ child.kind of
        | ChildMissing() => sets(m - 1, b, sp, info, domain, remaining, i + 1)
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), info.span))
        | ChildPresent() =>
            case+ set(b, info, domain, child.span, remaining) of
            | ~Some_vt(e) => Some_vt(e)
            | ~None_vt() => sets(m - 1, b, sp, info, domain, remaining, i + 1)
    end

fn all_sets{kind:int}{n,o,l,im:nat | o + l <= n; o + l <= SZ_MAX; im <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) = let
    val count = info.setCount
in
    sets(count, b, sp, info, domain, remaining, 0)
end

implement ot_context_validate{kind}{n,o,l,m}(b, sp, info, domain) = let
    var remaining: WorkLeft = OT_WORK_BUDGET
in
    case+ info.encoding of
    | ContextCoverages() => ot_context_rule_validate{kind}{n,m}(
            b,
            info.pattern,
            ContextCoverages(),
            info.glyphs,
            info.lookups,
            domain,
            remaining
        )
    | ContextGlyphs() => all_sets(b, sp, info, domain, remaining)
    | ContextClasses() => all_sets(b, sp, info, domain, remaining)
end
