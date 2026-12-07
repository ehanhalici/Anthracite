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
staload "data_font/opentype/context/ot_context_match_work.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
#include "foundation/arith_strict.hats"

implement ot_context_missing(domain) =
    @{
        domain = domain,
        matched = false,
        inputCount = 0,
        actions = @{offset = 0, length = 0},
        actionCount = 0,
        rule = 0
    }

(* Hot path (per match): the pattern's counts are uint16 and its action position is bounded by its type;
   the span's offset is a size, so the action span's offset adds without a check. *)
implement ot_context_result{kind}{m}(domain, p, rule) = let
    val count = p.actionCount
    and offset = p.span.offset
    and at = p.actionsAt
    and inputCount = p.inputCount
in
    @{
        domain = domain,
        matched = true,
        inputCount = inputCount,
        actions = @{offset = offset + at, length = 4 * count},
        actionCount = count,
        rule = rule
    }
end

fun outside{kind:int}(): OtContextActionRead(kind) = let
    val () = println!("event=context_action status=rejected reason=record_outside_span")
in
    ContextActionOutside()
end

fun found{kind:int}{bn,o,l,a:nat | o + l <= bn; a <= 262140}(
    b: !BufN(bn),
    sp: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind),
    at: int(a)
): OtContextActionRead(kind) = let
    val pw = ot_u16_row(b, sp, at)
    and lw = ot_u16_row(b, sp, at + 2)
in
    if pw.ok andalso lw.ok then
        ContextActionFound(@{domain = domain, position = pw.value, lookup = lw.value})
    else
        outside()
end

(* An action record lies inside the matched rule's span (validated); one outside it is logged and
   answers ContextActionOutside, which the caller rejects as a reference fault. The result's stored
   span is bound to the image once per record. *)
implement ot_context_action_n{kind}{bn,n,i}(b, result, index) = let
    val sp = ot_span_lift(result.actions)
in
    if ot_span_in(bufn_len(b), sp) then
        found(b, sp, result.domain, 4 * index)
    else
        outside()
end

implement ot_context_action(b, result, index) = let
    val () = buf_index_borrow(b)
    val r = ot_context_action_n(b, result, index)
    val () = buf_unindex_borrow(b)
in
    r
end

implement ot_context_dispose(program) = let
    val+ ~OtContextProgram(info, domain, cache) = program
in
    ot_cov_cache_dispose(cache)
end

implement ot_context_dispose_of(program) = let
    val+ ~OtContextProgramAt(info, domain, cache) = program
in
    ot_cov_cache_dispose(cache)
end
