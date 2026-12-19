#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"

implement utf8_unit_of{o}{m}(step) =
    if step.whole then
        @{cp = step.value, next = step.next, errors = 0}
    else
        @{cp = UNICODE_REPLACEMENT_SCALAR, next = step.next, errors = 1}

(* Every step advances past the offset and stays within the length: l - o is the metric. *)
fun measure{l,o,c,e:nat | o <= l; l <= SZ_MAX; e <= c; c <= o} .<l-o>. (
    length: int(l),
    source: !Buf,
    offset: int(o),
    count: int(c),
    errors: int(e)
):<1> Utf8MeasureOf(l) =
    if offset >= length then
        @{count = count, errors = errors}
    else let
        val item = utf8_unit_of{o}{l}(utf8_advance(source, length, offset))
    in
        measure(length, source, item.next, count + 1, errors + item.errors)
    end

implement utf8_measure(source, length) = measure(length, source, 0, 0, 0)
