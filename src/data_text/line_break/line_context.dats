#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_context.sats"
staload "data_text/line_break/line_tokens.sats"
staload "data_text/line_break/line_predicates.sats"
staload "data_text/line_break/line_groups.sats"

implement line_state_initial() =
    @{anchor = ~1, numeric = false, beforeNumeric = false, regional = 0}

fn anchored{i:nat | i < SZ_MAX}(s: LineState, t: LineToken, index: int(i)):<> LineAnchor =
    if line_is_sp(t.kind) then s.anchor else index

(* The parity of the regional-indicator run: flips on each one, 0 after any other token. *)
fn regional_after(s: LineState, t: LineToken):<> natLt(2) =
    if line_is_ri(t.kind) then 1 - s.regional else 0

implement line_state_advance(s, t, index) =
    @{
        anchor = anchored(s, t, index),
        numeric = line_is_nu(t.kind) orelse (line_is_number_sep(t.kind) andalso s.numeric),
        beforeNumeric = s.numeric,
        regional = regional_after(s, t)
    }

implement line_context_make(tokens, index, state) = let
    val anchor = state.anchor
in
    @{
        left = line_tokens_get(tokens, index - 1),
        right = line_tokens_get(tokens, index),
        before = line_tokens_get(tokens, index - 2),
        next = line_tokens_get(tokens, index + 1),
        next2 = line_tokens_get(tokens, index + 2),
        anchor = line_tokens_get(tokens, anchor),
        beforeAnchor = line_tokens_get(tokens, anchor - 1),
        state = state
    }
end
