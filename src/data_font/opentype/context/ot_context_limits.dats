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
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/opentype/context/ot_context_work.sats"
staload "data_font/opentype/context/ot_context_pattern.sats"
#include "foundation/arith_strict.hats"

fun merged{m:nat}(p: OtContextPatternOf(m), old: OtContextLimits): OtContextLimits =
    @{
        back = imax(p.backCount, old.back),
        input = imax(p.inputCount, old.input),
        look = imax(p.lookCount, old.look)
    }

(* ContextAccepted validated every set and rule child; a child that is absent or invalid
   contributes no pattern, so it adds nothing to the limits. *)
fun child_limits{n,im:nat}(
    b: !BufN(n),
    info: &OtContextInfoOf(im),
    child: OtChildSzOf(n),
    limits: OtContextLimits
): OtContextLimits =
    case+ child.kind of
    | ChildPresent() => merged{n}(ot_context_rule_info(b, child.span, info.mode), limits)
    | ChildMissing() => limits
    | ChildInvalid() => limits

fun rules
    {m,i,c,n,o,l,im:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 2 + 2 * c <= l; i + m == c}
    .<m>.
(
    left: int(m),
    b: !BufN(n),
    info: &OtContextInfoOf(im),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i),
    limits: OtContextLimits
): OtContextLimits =
    if left = 0 then
        limits
    else
        rules(
            left - 1,
            b,
            info,
            s,
            count,
            i + 1,
            child_limits(b, info, ot_context_rule(b, s, count, i), limits)
        )

(* ContextAccepted validated the rule count; a set that does not hold its words adds nothing. *)
fun outside(limits: OtContextLimits): OtContextLimits = let
    val () = println!("event=context_limits status=rejected reason=negative_count")
in
    limits
end

fun set_rules{n,o,l,im:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    info: &OtContextInfoOf(im),
    s: OtSpanAt(o, l),
    limits: OtContextLimits
): OtContextLimits =
    if s.length < 2 then
        outside(limits)
    else let
        val count = ot_u16_at(b, s, 0)
    in
        if 2 + 2 * count > s.length then
            outside(limits)
        else
            rules(count, b, info, s, count, 0, limits)
    end

fun sets{m,i,n,o,l,im:nat | o + l <= n; o + l <= SZ_MAX; im <= n; i + m <= 65535} .<m>. (
    left: int(m),
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(im),
    i: int(i),
    limits: OtContextLimits
): OtContextLimits =
    if left = 0 then
        limits
    else let
        val child = ot_context_set(b, sp, info, i)
    in
        case+ child.kind of
        | ChildMissing() => sets(left - 1, b, sp, info, i + 1, limits)
        | ChildInvalid() => sets(left - 1, b, sp, info, i + 1, limits)
        | ChildPresent() =>
            sets(left - 1, b, sp, info, i + 1, set_rules(b, info, child.span, limits))
    end

fun all_sets{n,o,l,im:nat | o + l <= n; o + l <= SZ_MAX; im <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(im),
    empty: OtContextLimits
): OtContextLimits = let
    val count = info.setCount
in
    sets(count, b, sp, info, 0, empty)
end

fun unbound(limits: OtContextLimits): OtContextLimits = let
    val () = println!("event=context_limits status=rejected reason=program_outside_image")
in
    limits
end

(* The program's stored span is bound to the image once per query. *)
fun bound{n,o,l,im:nat | o + l <= n; o + l <= SZ_MAX; im <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(im),
    empty: OtContextLimits
): OtContextLimits =
    case+ info.encoding of
    | ContextCoverages() => merged{im}(info.pattern, empty)
    | ContextGlyphs() => all_sets(b, sp, info, empty)
    | ContextClasses() => all_sets(b, sp, info, empty)

fun limited{n,im:nat}(b: !BufN(n), info: &OtContextInfoOf(im)): OtContextLimits = let
    val empty: OtContextLimits = @{back = 0, input = 0, look = 0}
in
    if info.image <= bufn_capacity(b) then
        bound(b, info.span, info, empty)
    else
        unbound(empty)
end

implement ot_context_limits_n(b, p) = let
    val+ OtContextProgram{m0}{n0}(info0, domain, c) = p
    var info: OtContextInfoOf(m0) = info0
in
    limited(b, info)
end

implement ot_context_limits_at{kind}{n,m}(b, p) = let
    val+ OtContextProgramAt(info0, domain, c) = p
    var info: OtContextInfoOf(m) = info0
    val empty: OtContextLimits = @{back = 0, input = 0, look = 0}
in
    bound(b, info.span, info, empty)
end

implement ot_context_limits(b, p) = let
    val () = buf_index_borrow(b)
    val r = ot_context_limits_n(b, p)
    val () = buf_unindex_borrow(b)
in
    r
end
