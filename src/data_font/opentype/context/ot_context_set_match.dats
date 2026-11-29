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

fun rules{m,nb,o,l,im:nat | o + l <= nb; im <= nb}{kind:int}{c,k,s:nat | s < k; 4 * k <= c} .<m>. (
    m: int(m),
    b: !BufN(nb),
    info: &OtContextInfoOf(im),
    domain: OtLayoutDomain(kind),
    set: OtSpanAt(o, l),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int,
    index: int,
    atom: OtContextAtom
): OtContextMatch(kind) =
    if m = 0 then
        ot_context_missing(domain)
    else let
        val child = ot_context_rule(b, set, index)
        val p = ot_context_rule_info(b, child.span, info.mode)
        val matched = ot_context_atoms_match(b, info, p, input, count, start, inputLimit, atom)
    in
        if matched then
            ot_context_result(domain, p, index)
        else
            rules(
                m - 1,
                b,
                info,
                domain,
                set,
                input,
                count,
                start,
                inputLimit,
                iadd(index, 1),
                atom
            )
    end

implement ot_context_sets_match{kind}{nb,o,l,m}{c,k,s}(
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
    if ilt(index, 0) orelse ige(index, info.setCount) then
        ot_context_missing(domain)
    else let
        val child = ot_context_set(b, sp, info, index)
    in
        case+ child.kind of
        | ChildMissing() => ot_context_missing(domain)
        | ChildInvalid() => ot_context_missing(domain)
        | ChildPresent() => let
                val w = ot_u16_row(b, child.span, 0)
            in (* hot path: no boxed Option_vt *)
                if w.ok then
                    rules(
                        w.value,
                        b,
                        info,
                        domain,
                        child.span,
                        input,
                        count,
                        start,
                        inputLimit,
                        0,
                        atom
                    )
                else let
                    val () =
                        println!("event=context_set_match status=rejected reason=set_outside_image")
                in
                    ot_context_missing(domain)
                end
            end
    end
