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

fn merged{m:nat}(p: OtContextPatternOf(m), old: OtContextLimits):<> OtContextLimits =
    @{
        back = max(p.backCount, old.back),
        input = max(p.inputCount, old.input),
        look = max(p.lookCount, old.look)
    }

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
    limits: &OtContextLimits >> OtContextLimits,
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
                | ~None_vt() => let
                        val () = limits := merged{n}(p, limits)
                    in
                        rules(m - 1, b, info, domain, set, count, remaining, limits, i + 1)
                    end
    end

fn set{kind:int}{n,o,l,im:nat | o + l <= n; o + l <= SZ_MAX; im <= n}(
    b: !BufN(n),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    s: OtSpanAt(o, l),
    remaining: &WorkLeft >> WorkLeft,
    limits: &OtContextLimits >> OtContextLimits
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
            rules(count, b, info, domain, s, count, remaining, limits, 0)
    end

(* The i-th of the m sets left of the c the table holds (i + m = c). *)
fun sets
    {m,i,n,o,l,h,c,im:nat |
        o + l <= n;
        o + l <= SZ_MAX;
        h <= 12;
        c <= 65535;
        h + 2 * c <= l;
        im <= n;
        i + m == c
    }
    {kind:int}
    .<m>.
(
    m: int(m),
    b: !BufN(n),
    table: OtContextSetsAt(o, l, h, c),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    remaining: &WorkLeft >> WorkLeft,
    limits: &OtContextLimits >> OtContextLimits,
    i: int(i)
):<1> Option_vt(OtError) =
    if m = 0 then
        None_vt()
    else let
        val child = ot_context_set(b, table, i)
    in
        case+ child.kind of
        | ChildMissing() => sets(m - 1, b, table, info, domain, remaining, limits, i + 1)
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), table.span))
        | ChildPresent() =>
            case+ set(b, info, domain, child.span, remaining, limits) of
            | ~Some_vt(e) => Some_vt(e)
            | ~None_vt() => sets(m - 1, b, table, info, domain, remaining, limits, i + 1)
    end

fn all_sets{kind:int}{n,im:nat | im <= n}(
    b: !BufN(n),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    remaining: &WorkLeft >> WorkLeft,
    limits: &OtContextLimits >> OtContextLimits
):<1> Option_vt(OtError) = let
    val table = info.sets
in
    sets(table.count, b, table, info, domain, remaining, limits, 0)
end

implement ot_context_validate{kind}{n,m}(b, info, domain, limits) = let
    var remaining: WorkLeft = OT_WORK_BUDGET
in
    case+ info.encoding of
    | ContextCoverages() => let
            val () = limits := merged{m}(info.pattern, limits)
        in
            ot_context_rule_validate{kind}{n,m}(
                b,
                info.pattern,
                ContextCoverages(),
                info.glyphs,
                info.lookups,
                domain,
                remaining
            )
        end
    | ContextGlyphs() => all_sets(b, info, domain, remaining, limits)
    | ContextClasses() => all_sets(b, info, domain, remaining, limits)
end
