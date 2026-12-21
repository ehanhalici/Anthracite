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
staload "data_font/opentype/context/ot_context_pattern.sats"
staload "data_font/opentype/context/ot_context_work.sats"
staload "data_font/opentype/context/ot_context_match_work.sats"
#include "foundation/arith_strict.hats"

(* The i-th of the m rules left of a set of rc offset words (i + m = rc), each a proven read. *)
fun rules
    {m,i,rc,nb,o,l,im:nat |
        o + l <= nb;
        o + l <= SZ_MAX;
        im <= nb;
        rc <= 65535;
        2 + 2 * rc <= l;
        i + m == rc
    }
    {kind:int}
    {c,k,s,w:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX}
    .<m>.
(
    m: int(m),
    b: !BufN(nb),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    set: OtSpanAt(o, l),
    rc: int(rc),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w),
    i: int(i),
    atom: OtContextAtom
):<1> OtContextMatch(kind) =
    if m = 0 then
        ot_context_missing(domain)
    else let
        val child = ot_context_rule(b, set, rc, i)
        val p = ot_context_rule_info(b, child.span, info.mode)
        val matched = ot_context_atoms_match(b, info, p, input, count, start, inputLimit, atom)
    in
        if matched then
            ot_context_result{kind}{nb}(domain, p)
        else
            rules(m - 1, b, info, domain, set, rc, input, count, start, inputLimit, i + 1, atom)
    end

fn outside{kind:int}(domain: OtLayoutDomain(kind)):<1> OtContextMatch(kind) = let
    val () = println!("event=context_set_match status=rejected reason=set_outside_image")
in
    ot_context_missing(domain)
end

(* hot path: no boxed Option_vt; the set's offset words are compared with its span once. *)
fun in_set
    {kind:int}
    {nb,o,l,im:nat | o + l <= nb; o + l <= SZ_MAX; im <= nb}
    {c,k,s,w:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX}
(
    b: !BufN(nb),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    set: OtSpanAt(o, l),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w),
    atom: OtContextAtom
):<1> OtContextMatch(kind) =
    if set.length < 2 then
        outside(domain)
    else let
        val rc = ot_u16_at(b, set, 0)
    in
        if 2 + 2 * rc > set.length then
            outside(domain)
        else
            rules(rc, b, info, domain, set, rc, input, count, start, inputLimit, 0, atom)
    end

implement ot_context_sets_match{kind}{nb,o,l,m}{i}{c,k,s,w}(
    b,
    sp,
    info,
    domain,
    input,
    count,
    start,
    inputLimit,
    index,
    atom
) =
    if index < 0 then
        ot_context_missing(domain)
    else if index >= info.setCount then
        ot_context_missing(domain)
    else let
        val child = ot_context_set{nb,o,l,m}(b, sp, info, index)
    in
        case+ child.kind of
        | ChildMissing() => ot_context_missing(domain)
        | ChildInvalid() => ot_context_missing(domain)
        | ChildPresent() =>
            in_set(b, info, domain, child.span, input, count, start, inputLimit, atom)
    end
