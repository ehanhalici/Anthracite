#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_break_map.sats"

(* One byte per slot of two flags: bit 0 is a break opportunity, bit 1 a
   mandatory break (written with bit 0). Every byte reads as a boundary. *)
fn stored(boundary: LineBreak):<> [v:nat | v < 4] int(v) =
    case+ boundary of
    | BreakForbidden() => 0
    | BreakOptional() => 1
    | BreakMandatory() => 3

fn loaded{v:nat}(byte: int(v)):<> LineBreak =
    if byte % 4 >= 2 then
        BreakMandatory()
    else if byte % 2 = 1 then
        BreakOptional()
    else
        BreakForbidden()

implement line_breaks_sized{n}(count) = LineBreakMap(bufn_make(count + 1), count)

implement line_breaks_make{n}(count) = LineBreakMap(bufn_make(g1int_add(count, 1)), count)

implement line_breaks_put_at(map, index, decision) = let
    val+ LineBreakMap(b, n) = map
in
    bufn_set(b, index, stored(decision))
end

implement line_break_at(map, index) = let
    val+ LineBreakMap(b, n) = map
in
    loaded(bufn_get(b, index))
end

implement line_break_opt(map, index) = let
    val n = line_break_count(map)
in
    if index < 0 then
        @(false, BreakForbidden())
    else if index > n then
        @(false, BreakForbidden())
    else
        @(true, line_break_at(map, index))
end

implement line_break_count(map) = let
    val+ LineBreakMap(b, n) = map
in
    n
end

implement line_breaks_dispose(map) = let
    val+ ~LineBreakMap(b, n) = map
in
    bufn_free(b)
end
