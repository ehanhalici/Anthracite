#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "data_text/utf8/utf8.sats"

(* The walks below stay inside [0, l) with l <= t (the text length): a limit past
   the end of the text is the end of the text. *)
fun byte_at{n,t:nat}{o,l:nat | o < l; l <= t}(
    d: !DocOf(n, t),
    l: int(l),
    offset: int(o),
    relative: int
): [v:nat | v < 256] int(v) =
    if ilt(relative, isub(l, offset)) then (
        case+ text_ix(l, iadd(offset, relative)) of
        | @{found = true, at = p} => doc_byte_at(d, p)
        | @{found = false, at = _} => 0
    ) else
        0

fun next{n,t:nat}{o,l:nat | o < l; l <= t}(d: !DocOf(n, t), offset: int(o), l: int(l)): int = let
    val [a:int] size = utf8_window_size(l, offset)
    val window: Utf8WindowOf(a) = @{
        available = size,
        first = doc_byte_at(d, offset),
        second = byte_at(d, l, offset, 1),
        third = byte_at(d, l, offset, 2),
        fourth = byte_at(d, l, offset, 3)
    }
    val step = utf8_window_advance(window, l, offset)
in
    step.next
end

(* Each step consumes at least one byte, so the bytes left (l - start) bound
   the steps; a step that did not move (never produced for start < l) just
   ends the walk where it stands. *)
fun advance{n,t:nat}{l:nat | l <= t}{left:nat} .<left>. (
    left: int(left),
    d: !DocOf(n, t),
    l: int(l),
    start: int,
    count: int
): int =
    if ile(count, 0) then
        start
    else if left = 0 then
        start
    else (
        case+ text_ix(l, start) of
        | @{found = false, at = _} => start
        | @{found = true, at = p} => advance(left - 1, d, l, next(d, p, l), isub(count, 1))
    )

fun count{n,t:nat}{l:nat | l <= t}{left,c:nat} .<left>. (
    left: int(left),
    d: !DocOf(n, t),
    l: int(l),
    start: int,
    total: int(c)
): [r:nat] int(r) =
    if left = 0 then
        total
    else (
        case+ text_ix(l, start) of
        | @{found = false, at = _} => total
        | @{found = true, at = p} => count(left - 1, d, l, next(d, p, l), total + 1)
    )

(* The bytes left from start to the limit: a start past the limit leaves none, so
   the walk ends where it stands (advance) or counts nothing (count). *)
fun advance_to{n,t:nat}{l:nat | l <= t}(d: !DocOf(n, t), l: int(l), start: int, n: int): int = let
    val left = airlock_int(isub(l, start))
in
    if left >= 0 then
        advance(left, d, l, start, n)
    else
        start
end

fun count_to{n,t:nat}{l:nat | l <= t}(d: !DocOf(n, t), l: int(l), start: int): [r:nat] int(r) = let
    val left = airlock_int(isub(l, start))
in
    if left >= 0 then
        count(left, d, l, start, 0)
    else
        0
end

implement doc_advance_cps(d, start, limit, n) = let
    val t = doc_text_len(d)
    val [l:int] l = airlock_int(limit)
in
    if l < 0 then
        start
    else if l > t then
        advance_to(d, t, start, n)
    else
        advance_to(d, l, start, n)
end

implement doc_codepoints(d, start, limit) = let
    val t = doc_text_len(d)
    val [l:int] l = airlock_int(limit)
in
    if l < 0 then
        0
    else if l > t then
        count_to(d, t, start)
    else
        count_to(d, l, start)
end
