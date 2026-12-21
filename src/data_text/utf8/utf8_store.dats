#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"

fun store{l,o:nat | o <= l; l <= UTF8_DECODE_LIMIT}{i,n:nat} .<n>. (
    left: int(n),
    length: int(l),
    source: !Buf,
    offset: int(o),
    text: !ScalarTextOf(i + n),
    index: int(i)
):<1> bool =
    (* false: the storing pass met a different byte count than the measuring pass. *)
    if left = 0 then
        offset = length
    else if offset >= length then
        false
    else let
        val item = utf8_unit_of{o}{l}(utf8_advance(source, length, offset))
        val () = scalar_put_at(text, index, item.cp, offset, item.next)
        val count = scalar_count(text) (* its type bounds index + 1 *)
    in
        store(left - 1, length, source, item.next, text, index + 1)
    end

implement utf8_store(source, length, text) = store(scalar_count(text), length, source, 0, text, 0)
