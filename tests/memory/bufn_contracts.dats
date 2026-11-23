#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"

#define CAPACITY 16

(* Fills every byte with its index: the loop bound is the static capacity. *)
fun fill{n:nat}{i:nat | i <= n} .<n-i>. (b: !BufN(n), i: int(i)): void =
  if i < bufn_capacity(b) then let val () = bufn_set(b, i, iadd(i, 1)) in fill(b, i + 1) end else ()
fun sum{n:nat}{i:nat | i <= n} .<n-i>. (b: !BufN(n), i: int(i), acc: int): int =
  if i < bufn_capacity(b) then sum(b, i + 1, iadd(acc, bufn_get(b, i))) else acc

fun bytes_ok(): bool = let
  val b = bufn_make(CAPACITY) val () = fill(b, 0) val total = sum(b, 0, 0)
  val () = bufn_free(b)
in ieq(total, 136) end
fun words_ok(): bool = let
  val b = bufn_make(CAPACITY) val () = bufn_set32(b, 3, 16909060)
  val ok = ieq(bufn_get32(b, 3), 16909060) andalso ieq(bufn_get(b, 12), 4)
  val () = bufn_free(b)
in ok end
fun index_ok(): bool = let
  val b = bufn_make(CAPACITY)
  val @(inside, k) = bufn_index(b, 15) val @(outside, _) = bufn_index(b, 16) val @(negative, _) = bufn_index(b, ~1)
  val () = if inside then bufn_set(b, k, 7) else ()
  val ok = inside andalso not(outside) andalso not(negative) andalso ieq(bufn_get(b, 15), 7)
  val () = bufn_free(b)
in ok end
(* An owned Buf moves to the indexed view and back without a copy. *)
fun first_byte{n:nat}(b: !BufN(n)): int = if bufn_capacity(b) > 0 then bufn_get(b, 0) else ~1
fun round_trip_ok(): bool = let
  var b = buf_make(8) val () = buf_push(b, 65) val () = buf_push(b, 66)
  val owned: Buf = b val [k:int] n = buf_index_open(owned)
  val same = ieq(bufn_len(n), 2) andalso ieq(first_byte(n), 65)
  val back = buf_index_close(n) val second = buf_peek(back, 1) val () = buf_free(back)
in same andalso ieq(second, 66) end

implement main0() = let
  val before = mem_live()
  val ok = bytes_ok() andalso words_ok() andalso index_ok() andalso round_trip_ok() andalso ieq(before, mem_live())
  val () = println!("event=bufn_contracts ok=", ok)
in if ok then () else exit(1) end
