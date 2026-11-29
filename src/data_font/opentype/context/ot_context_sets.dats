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
#include "foundation/nat_ix.hats"

fun rules{n,o,l,m,im:nat | o + l <= n; im <= n}{kind:int} .<m>. (
    m: int(m),
    b: !BufN(n),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    set: OtSpanAt(o, l),
    remaining: &int >> _,
    i: int
): Option_vt(OtError) =
    if m = 0 then
        None_vt()
    else let
        val child = ot_context_rule(b, set, i)
    in
        case+ child.kind of
        | ChildMissing() => Some_vt(ot_error(OtBounds(), set))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), set))
        | ChildPresent() =>
            case+ ot_context_rule_parse(b, child.span, info.mode) of
            | ~PatternRejected(e) => Some_vt(e)
            | ~PatternAccepted(p) =>
                case+ ot_context_rule_validate(
                    b,
                    p,
                    info.encoding,
                    info.glyphs,
                    info.lookups,
                    domain,
                    remaining
                ) of
                | ~Some_vt(e) => Some_vt(e)
                | ~None_vt() => rules(m - 1, b, info, domain, set, remaining, iadd(i, 1))
    end

fun set{kind:int}{n,o,l,im:nat | o + l <= n; im <= n}(
    b: !BufN(n),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    s: OtSpanAt(o, l),
    remaining: &int >> _
): Option_vt(OtError) =
    if s.length < 2 then
        Some_vt(ot_error(OtBounds(), s))
    else let
        val count = ot_u16n(b, s, 0)
    in
        if not(ot_rows_fit(s, 2, count, 2)) then
            Some_vt(ot_error(OtBounds(), s))
        else if not(ot_layout_charge(remaining, iadd(count, 1))) then
            Some_vt(ot_error(OtCapacity(), s))
        else
            rules(count, b, info, domain, s, remaining, 0)
    end

fun sets{m,n,o,l,im:nat | o + l <= n; im <= n}{kind:int} .<m>. (
    m: int(m),
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    remaining: &int >> _,
    i: int
): Option_vt(OtError) =
    if m = 0 then
        None_vt()
    else let
        val child = ot_context_set(b, sp, info, i)
    in
        case+ child.kind of
        | ChildMissing() => sets(m - 1, b, sp, info, domain, remaining, iadd(i, 1))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), info.span))
        | ChildPresent() =>
            case+ set(b, info, domain, child.span, remaining) of
            | ~Some_vt(e) => Some_vt(e)
            | ~None_vt() => sets(m - 1, b, sp, info, domain, remaining, iadd(i, 1))
    end

fun all_sets{kind:int}{n,o,l,im:nat | o + l <= n; im <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    remaining: &int >> _
): Option_vt(OtError) =
    case+ nat_ix(info.setCount) of
    | ~Some_vt(m) => sets(m, b, sp, info, domain, remaining, 0)
    | ~None_vt() => let
            val () = println!("event=context_sets status=rejected reason=negative_set_count")
        in
            Some_vt(ot_error(OtBounds(), info.span))
        end

implement ot_context_validate{kind}{n,o,l,m}(b, sp, info, domain) = let
    var remaining: int = OT_WORK_BUDGET
in
    case+ info.encoding of
    | ContextCoverages() => ot_context_rule_validate(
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
