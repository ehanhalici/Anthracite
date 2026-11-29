#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_break_map.sats"

(* One byte per slot of two flags: bit 0 is a break opportunity, bit 1 a
   mandatory break (written with bit 0). Every byte reads as a boundary. *)
fun stored(boundary: LineBreak): int =
    case+ boundary of
    | BreakForbidden() => 0
    | BreakOptional() => 1
    | BreakMandatory() => 3

fun loaded(byte: int): LineBreak =
    if ige(imod(byte, 4), 2) then
        BreakMandatory()
    else if ieq(imod(byte, 2), 1) then
        BreakOptional()
    else
        BreakForbidden()

implement line_breaks_make{n}(count) = LineBreakMap(bufn_make(count + 1), count)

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

implement line_breaks_put_opt(map, index, decision) = let
    val n = line_break_count(map)
    val k = airlock_int(index)
in
    if k < 0 then
        false
    else if k > n then
        false
    else let
        val () = line_breaks_put_at(map, k, decision)
    in
        true
    end
end

implement line_break_opt(map, index) = let
    val n = line_break_count(map)
    val k = airlock_int(index)
in
    if k < 0 then
        @(false, BreakForbidden())
    else if k > n then
        @(false, BreakForbidden())
    else
        @(true, line_break_at(map, k))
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
