#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/grapheme/grapheme.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/grapheme/source_grapheme.sats"

fun finish(at: int, pos: int, lower: int, previous: int): SourceBoundaries =
    if ieq(at, lower) then
        @{previous = previous, lower = lower, upper = lower, next = pos}
    else
        @{previous = lower, lower = lower, upper = pos, next = pos}

(* Every decoded step lies in (pos, n]: n - pos is the metric. *)
fun walk{n,pos:nat | pos <= n} .<n-pos>. (
    n: int(n),
    db: !UnicodeDb,
    b: !Buf,
    at: int,
    pos: int(pos),
    state: GraphemeState,
    lower: int,
    previous: int
): SourceBoundaries =
    if pos >= n then
        finish(at, n, if ieq(at, n) then n else lower, if ieq(at, n) then lower else previous)
    else let
        val decoded = utf8_advance(b, n, pos)
        val step = grapheme_step(db, state, decoded.value)
    in
        if step.boundary andalso igt(pos, at) then
            finish(at, pos, lower, previous)
        else
            walk(
                n,
                db,
                b,
                at,
                decoded.next,
                step.state,
                if step.boundary then pos else lower,
                if step.boundary then lower else previous
            )
    end

(* The length and the offset enter indexed code once, as the 32-bit ints they are; a negative length (an
   offset above it) is rejected as None, like every other invalid span. *)
implement source_grapheme_query(db, b, n, at) = let
    val length = int_of_llint(llint_of_any_int(n))
    val offset = int_of_llint(llint_of_any_int(at))
in
    if offset < 0 then
        None_vt()
    else if offset > length then
        None_vt()
    else if length > buf_cap(b) then
        None_vt()
    else
        Some_vt(walk(length, db, b, offset, 0, grapheme_initial(), 0, 0))
end
