#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/units.hats"

staload "mem.sats"
staload "airlock.sats"
staload "mem_c.sats"
staload "os/fs.sats"


staload "core_runtime/kernel/thread_stats.sats"
macdef mem_note_alloc(n) = thread_stats_alloc(,(n))
(* After the block went back to the allocator (see thread_stats_freed). *)
macdef mem_note_freed(n) = thread_stats_freed(,(n))

(* The buffer owns an arrayptr: the byte view and the free-proof travel
   together. The arrayptr holds n + 1 bytes for capacity n: the extra byte stays 0, so
   a full buffer (len = n) still reaches C as a terminated string (BUG-040). Every index check below is
   discharged by the type checker. *)
datavtype Buf_(int) =
  | {l:addr}{n:nat} BUF(n) of (arrayptr(byte, l, n+1), int(n), [m:nat | m <= n] int(m))
(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absviewtype). Kanit disi cast veya ham C yoktur. *)
assume Buf = [n:nat] Buf_(n)
(* 8th approved owner: the indexed view of the same representation. *)
assume BufN(n) = Buf_(n)

(* ---- bounds-checked byte access ---- *)

fun bounds_failed(i: int, cap: int): void = let
  val () = println!("event=buf_bounds status=failed index=", i, " capacity=", cap)
in anth_die_void() end

fun byte_get{l:addr}{n:nat}(
  A: !arrayptr(byte, l, n+1), cap: int(n), i: int
) : int = let val k = airlock_int(i) in
  if k >= 0 then
    (if k < cap then byte2int0(arrayptr_get_at(A, g1int2uint_int_size(k))) else let val () = bounds_failed(i, cap) in 0 end)
  else let val () = bounds_failed(i, cap) in 0 end end

fun byte_put{l:addr}{n:nat}(
  A: !arrayptr(byte, l, n+1), cap: int(n), i: int, v: int
) : void = let val k = airlock_int(i) in
  if k >= 0 then
    (if k < cap then arrayptr_set_at(A, g1int2uint_int_size(k), int2byte0(v)) else bounds_failed(i, cap))
  else bounds_failed(i, cap) end

(* little-endian 32-bit word at byte offset 4*i (x86 native layout) *)

fun word_get_at{l:addr}{n:nat}{i:nat | 4*i+4 <= n}(
  A: !arrayptr(byte, l, n+1), cap: int(n), i: int(i)
) : int = let
  val b0 = g0int2uint_int_uint(byte2int0(arrayptr_get_at(A, g1int2uint_int_size(4*i))))
  val b1 = g0int2uint_int_uint(byte2int0(arrayptr_get_at(A, g1int2uint_int_size(4*i+1))))
  val b2 = g0int2uint_int_uint(byte2int0(arrayptr_get_at(A, g1int2uint_int_size(4*i+2))))
  val b3 = g0int2uint_int_uint(byte2int0(arrayptr_get_at(A, g1int2uint_int_size(4*i+3))))
  val w = g0uint_lor(g0uint_lor(b0, g0uint_lsl(b1, 8)), g0uint_lor(g0uint_lsl(b2, 16), g0uint_lsl(b3, 24)))
in
  g0uint2int_uint_int(w)
end

fun word_put_at{l:addr}{n:nat}{i:nat | 4*i+4 <= n}(
  A: !arrayptr(byte, l, n+1), cap: int(n), i: int(i), v: int
) : void = let
  val u = g0int2uint_int_uint(v)
  val () = arrayptr_set_at(A, g1int2uint_int_size(4*i), uint2byte0(u))
  val () = arrayptr_set_at(A, g1int2uint_int_size(4*i+1), uint2byte0(g0uint_lsr(u, 8)))
  val () = arrayptr_set_at(A, g1int2uint_int_size(4*i+2), uint2byte0(g0uint_lsr(u, 16)))
  val () = arrayptr_set_at(A, g1int2uint_int_size(4*i+3), uint2byte0(g0uint_lsr(u, 24)))
in
end

fun word_get{l:addr}{n:nat}(
  A: !arrayptr(byte, l, n+1), cap: int(n), i: int
) : int =
  if i >= 0 then
    (if cap >= WORD32_BYTES andalso i <= (cap-WORD32_BYTES)/WORD32_BYTES
      then word_get_at(A, cap, airlock_word(i, cap)) else let val () = bounds_failed(i, cap) in 0 end)
  else let val () = bounds_failed(i, cap) in 0 end

fun word_put{l:addr}{n:nat}(
  A: !arrayptr(byte, l, n+1), cap: int(n), i: int, v: int
) : void =
  if i >= 0 then
    (if cap >= WORD32_BYTES andalso i <= (cap-WORD32_BYTES)/WORD32_BYTES
      then word_put_at(A, cap, airlock_word(i, cap), v) else bounds_failed(i, cap))
  else bounds_failed(i, cap)

(* ---- construction / destruction ---- *)

fun make_pos{n:pos}(n: int(n)): Buf_(n) = let
  val (pf, pfgc | p) = malloc_gc(i2sz(n+1))
  val _ = c_memset(p, 0, g1int2uint_int_size(n+1))
  val () = mem_note_alloc(n)
  val A = arrayptr_encode(b0ytes2bytes_v(pf), pfgc | p)
in
  BUF(A, n, 0)
end

fun grow_target{a,b:nat | b >= 1}(a: int(a), b: int(b)): [c:pos | a <= c; b <= c] int(c) =
  if a > b then a else b

fun len_clamp{a,b:nat}(a: int(a), b: int(b)): [c:nat | c <= b] int(c) =
  if a < b then a else b

fun resize_pos{c:nat}{n:pos}(b: &Buf_(c) >> Buf_(n), n: int(n)): void = let
  val+~BUF(A, cap, len) = b
  val (pf, pfgc | p) = malloc_gc(i2sz(n+1))
  val _ = c_memset(p, 0, g1int2uint_int_size(n+1))
  val ncopy: int = (if cap < n then cap else n): int
  val _ = c_memcpy(p, arrayptr2ptr(A), g0int2uint_int_size(ncopy))
  val () = arrayptr_free(A)
  val () = mem_note_freed(cap)
  val () = mem_note_alloc(n)
  val len2 = len_clamp(len, n)
  val A2 = arrayptr_encode(b0ytes2bytes_v(pf), pfgc | p)
in
  b := BUF(A2, n, len2)
end

(* ---- public API ---- *)

implement buf_make(n0) =
  if n0 >= 1 then make_pos(airlock_pos(n0)) else make_pos(1)

implement buf_free(b) = let
  val+~BUF(A, cap, len) = b
  val () = arrayptr_free(A)
in
  mem_note_freed(cap)
end

implement buf_cap(b) =
  case+ b of
  | @BUF(A, cap, len) => let
      val c = cap
    in
      fold@(b); c
    end

implement buf_len(b) =
  case+ b of
  | @BUF(A, cap, len) => let
      val k = len
    in
      fold@(b); k
    end

implement seen_int(x) =
  if x >= 0 then () else ()

implement seen_uint(x) =
  seen_int(anth_u2i(x))

implement seen_buf(b) =
  seen_int(buf_len(b))

(* The length never exceeds the capacity (it is stored as an int(m) with
   m <= n), so bufn_len hands that bound to its callers. *)
fun length_put{n:nat}(cap: int(n), len: &([m:nat | m <= n] int(m)) >> _, v: int): void = let
  val k = airlock_int(v)
in
  if k >= 0 then (if k <= cap then len := k else bounds_failed(v, cap))
  else bounds_failed(v, cap)
end

implement buf_set_len(b, n) =
  case+ b of
  | @BUF(A, cap, len) => let
      val () = length_put(cap, len, n)
    in
      fold@(b)
    end

implement buf_get(b, i) =
  case+ b of
  | @BUF(A, cap, len) => let
      val c = byte_get(A, cap, i)
    in
      fold@(b); c
    end

fun byte_or_zero{l:addr}{n:nat}(A: !arrayptr(byte, l, n+1), cap: int(n), i: int): int = let
  val k = airlock_int(i) in
  if k >= 0 then (if k < cap then byte2int0(arrayptr_get_at(A, g1int2uint_int_size(k))) else 0) else 0 end
implement buf_get_or_zero(b, i) =
  case+ b of
  | @BUF(A, cap, len) => let val c = byte_or_zero(A, cap, i) in fold@(b); c end

implement buf_set(b, i, v) =
  case+ b of
  | @BUF(A, cap, len) => let
      val () = byte_put(A, cap, i, v)
    in
      fold@(b)
    end

implement buf_get32(b, i) =
  case+ b of
  | @BUF(A, cap, len) => let
      val c = word_get(A, cap, i)
    in
      fold@(b); c
    end

implement buf_set32(b, i, v) =
  case+ b of
  | @BUF(A, cap, len) => let
      val () = word_put(A, cap, i, v)
    in
      fold@(b)
    end

implement buf_ptr(b) =
  case+ b of
  | @BUF(A, cap, len) => let
      val q = arrayptr2ptr(A)
    in
      fold@(b); q
    end

(* The spare byte at index cap is zeroed at allocation and never written (every
   write is checked against cap), so the bytes reach C terminated within the
   allocation even when the buffer is full (BUG-040). *)
implement buf_cstr(b) =
  case+ b of
  | @BUF(A, cap, len) => let
      val s = ptr_string(arrayptr2ptr(A))
    in
      fold@(b); s
    end


implement buf_resize(b, n0) =
  if n0 >= 1 then resize_pos(b, airlock_pos(n0)) else ()

implement buf_ensure(b, n) = let
  val cap = buf_cap(b)
in
  if cap >= n then ()
  else let
    val n2: int = (if cap * 2 > n then cap * 2 else n): int
  in
    buf_resize(b, n2)
  end
end

implement buf_append(b, p, n) = let
  val len = buf_len(b)
  val () = buf_ensure(b, len + n + 1)
  val () =
    if n > 0 then let
      val+@BUF(A, cap, ln) = b
      val _ = c_memcpy(ptr_add<byte>(arrayptr2ptr(A), len), p, g0int2uint_int_size(n))
    in
      fold@(b)
    end else ()
  val () = buf_set_len(b, len + n)
  val () = buf_set(b, len + n, 0)
in
end

implement buf_push(b, v) = let
  val len = buf_len(b)
  val () = buf_ensure(b, len + 2)
  val () = buf_set(b, len, v)
  val () = buf_set_len(b, len + 1)
in
end

implement buf_zero(b) =
  case+ b of
  | @BUF(A, cap, len) => let
      val _ = c_memset(arrayptr2ptr(A), 0, g0int2uint_int_size(cap))
      val () = len := 0
    in
      fold@(b)
    end

implement buf_set_f32(b, i, v) =
  case+ b of
  | @BUF(A, cap, len) => let
      val inside = i >= 0 andalso cap >= WORD32_BYTES andalso i <= (cap-WORD32_BYTES)/WORD32_BYTES
      val () = if inside then mem_set_f32(arrayptr2ptr(A), cap, i, v) else bounds_failed(i, cap)
    in
      fold@(b)
    end

implement buf_append_at(dst, src, st, n) =
  if n > 0 then let
    val cap = buf_cap(src)
    val p = mem_ptr_at(buf_ptr(src), cap, st)
  in
    buf_append(dst, p, n)
  end else ()


implement buf_copy_range(dst, dst_off, src, src_off, n) =
  if n > 0 then let
    val dcap = buf_cap(dst)
    val scap = buf_cap(src)
    val dp = buf_ptr(dst)
    val sp = buf_ptr(src)
    val () = anth_buf_copy_c(dp, dcap, dst_off, sp, scap, src_off, n)
  in
  end else ()

implement buf_move_within(b, dst_off, src_off, n) =
  if n > 0 then let
    val cap = buf_cap(b)
    val p = buf_ptr(b)
    val () = anth_buf_copy_c(p, cap, dst_off, p, cap, src_off, n)
  in
  end else ()

implement buf_copy_to_ptr(src, src_off, dst, dst_cap, dst_off, n) =
  if n > 0 then let
    val scap = buf_cap(src)
    val sp = buf_ptr(src)
    val () = anth_copy_to_ptr_c(sp, scap, src_off, dst, dst_cap, dst_off, n)
  in
  end else ()

implement mem_live() = thread_stats_live()

implement u_zero() = g0int2uint_int_uint(0)

implement u_of(n) = if n < 0 then g0int2uint_int_uint(0) else g0int2uint_int_uint(n)

implement anth_iand(a, n) = g0uint2int_uint_int(g0uint_land(g0int2uint_int_uint(a), g0int2uint_int_uint(n)))

implement anth_bit(a, m) = if g0uint2int_uint_int(g0uint_land(g0int2uint_int_uint(a), g0int2uint_int_uint(m))) <> 0 then 1 else 0

implement anth_u32(hi, lo) = let
  val hi16 = g0uint_land(g0int2uint_int_uint(hi), 65535u)
  val lo16 = g0uint_land(g0int2uint_int_uint(lo), 65535u)
  val v = g0uint_lor(g0uint_lsl(hi16, 16), lo16)
in
  if v > 2147483647u then 0 else g0uint2int_uint_int(v)
end

implement anth_ms(a, b) = let
  val d0 = b - a
  val d = if d0 < 0L then 0L else d0 / 1000000L
  val cap = g0int2int_int_lint(SIGNED_INT_MAX_VALUE)
in
  if d > cap then SIGNED_INT_MAX_VALUE else g0int2int_lint_int(d)
end

implement anth_i2lint(n) = g0int2int_int_lint(n)

implement anth_i2sz(n) = if n < 0 then g0int2uint_int_size(0) else g0int2uint_int_size(n)

implement anth_d2f(d) = g0float2float_double_float(d)

implement anth_u2i(v) = if v > 2147483647u then 0 else g0uint2int_uint_int(v)

(* ---- indexed owner (BufN) ---- *)

implement bufn_make(n) = make_pos(n)
implement bufn_free(b) = buf_free(buf_index_close(b))
implement buf_index_open(b) = b
implement buf_index_close(b) = b
implement bufn_capacity(b) = case+ b of | @BUF(A, cap, len) => let val c = cap in fold@(b); c end
implement bufn_len(b) = case+ b of | @BUF(A, cap, len) => let val k = len in fold@(b); k end
implement bufn_set_len(b, n) = case+ b of | @BUF(A, cap, len) => let val () = len := n in fold@(b) end
(* An unsigned char is 0..255; the owner states it as an index fact. *)
fun byte_value(c: int): [v:nat | v < 256] int(v) = let
  val [v:int] v = airlock_int(c)
in
  if v >= 0 then (if v < 256 then v else let val () = anth_die_void() in 0 end)
  else let val () = anth_die_void() in 0 end
end
implement bufn_get(b, i) = case+ b of
  | @BUF(A, cap, len) => let val c = byte_value(byte2int0(arrayptr_get_at(A, g1int2uint_int_size(i)))) in fold@(b); c end
implement bufn_set(b, i, v) = case+ b of
  | @BUF(A, cap, len) => let val () = arrayptr_set_at(A, g1int2uint_int_size(i), int2byte0(v)) in fold@(b) end
implement bufn_get32(b, i) = case+ b of
  | @BUF(A, cap, len) => let val c = word_get_at(A, cap, i) in fold@(b); c end
implement bufn_set32(b, i, v) = case+ b of
  | @BUF(A, cap, len) => let val () = word_put_at(A, cap, i, v) in fold@(b) end
implement bufn_set_f32(b, i, v) = case+ b of
  | @BUF(A, cap, len) => let val () = mem_set_f32(arrayptr2ptr(A), cap, i, v) in fold@(b) end
implement bufn_index(b, i) = let val n = bufn_capacity(b) val k = airlock_int(i) in
  if k >= 0 then (if k < n then @(true, k) else @(false, 0)) else @(false, 0) end
implement bufn_cstr(b) = case+ b of
  | @BUF(A, cap, len) => let val s = ptr_string(arrayptr2ptr(A)) in fold@(b); s end
implement bufn_ptr(b) = case+ b of | @BUF(A, cap, len) => let val q = arrayptr2ptr(A) in fold@(b); q end
implement buf_index_var(b) = ()
implement buf_unindex_var(b) = ()

(* Growth to a proven capacity: the result type says need <= m, so the writes
   that follow are discharged by the type checker. The policy is buf_ensure's
   (at least double). *)
implement bufn_reserve(b, need) = let
  val cap = bufn_capacity(b)
in
  if need <= cap then ()
  else resize_pos(b, grow_target(2 * cap, need))
end

(* ---- total range scans (see mem.sats) ---- *)

(* x clamped into [0, m]; the result never lies below x unless x is past m
   (clamp_lo), and never above x unless x is negative (clamp_hi). *)
fun clamp_lo{m:nat}{x:int}(m: int(m), x: int(x)): [h:nat | h <= m; h >= x || (x > m && h == m)] int(h) =
  if x < 0 then 0 else if x < m then x else m

fun clamp_hi{m:nat}{x:int}(m: int(m), x: int(x)): [h:nat | h <= m; h <= x || (x < 0 && h == 0)] int(h) =
  if x < 0 then 0 else if x < m then x else m

fun clamp_to{m:nat}(m: int(m), x: int): [h:nat | h <= m] int(h) = let
  val k = airlock_int(x)
in
  if k < 0 then 0 else if k < m then k else m
end

fun is_class(v: int, c1: int, c2: int): bool = if v = c1 then true else v = c2

(* first i in [i, h) whose byte is in {c1,c2} (want) / not in it (not want) *)
fun scan_fwd{l:addr}{n:nat}{i,h:nat | i <= h; h <= n} .<h-i>. (
  A: !arrayptr(byte, l, n+1), i: int(i), h: int(h), c1: int, c2: int, want: bool
) : [r:int | r >= ~1; r < 0 || (i <= r && r < h)] int(r) =
  if i < h then let
    val v = byte2int0(arrayptr_get_at(A, g1int2uint_int_size(i)))
    val inn = is_class(v, c1, c2)
    val hit = (if want then inn else not(inn))
  in
    if hit then i else scan_fwd{l}{n}{i+1,h}(A, i + 1, h, c1, c2, want)
  end else ~1

(* last i in [lo, i) whose byte matches *)
fun scan_bwd{l:addr}{n:nat}{lo,i:nat | lo <= i; i <= n} .<i-lo>. (
  A: !arrayptr(byte, l, n+1), lo: int(lo), i: int(i), c1: int, c2: int, want: bool
) : [r:int | r >= ~1; r < 0 || (lo <= r && r < i)] int(r) =
  if i > lo then let
    val j = i - 1
    val v = byte2int0(arrayptr_get_at(A, g1int2uint_int_size(j)))
    val inn = is_class(v, c1, c2)
    val hit = (if want then inn else not(inn))
  in
    if hit then j else scan_bwd{l}{n}{lo,i-1}(A, lo, j, c1, c2, want)
  end else ~1

fun fwd_in{l:addr}{n:nat}{m:nat | m <= n}{f,t:int}(
  A: !arrayptr(byte, l, n+1), cap: int(n), len: int(m), from: int(f), to: int(t), c1: int, c2: int, want: bool
) : [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r) = let
  val [lo:int] lo = clamp_lo(len, from)
  val [hi:int] hi = clamp_hi(len, to)
in
  if lo <= hi then let
    val [r:int] r = scan_fwd{l}{n}{lo,hi}(A, lo, hi, c1, c2, want)
  in
    if r < 0 then ~1 else r
  end else ~1
end

fun bwd_in{l:addr}{n:nat}{m:nat | m <= n}{f,t:int}(
  A: !arrayptr(byte, l, n+1), cap: int(n), len: int(m), from: int(f), to: int(t), c1: int, c2: int, want: bool
) : [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r) = let
  val [lo:int] lo = clamp_lo(len, from)
  val [hi:int] hi = clamp_hi(len, to)
in
  if lo <= hi then let
    val [r:int] r = scan_bwd{l}{n}{lo,hi}(A, lo, hi, c1, c2, want)
  in
    if r < 0 then ~1 else r
  end else ~1
end

implement buf_find_byte(b, from, to, c) = case+ b of
  | @BUF(A, cap, len) => let val k = len val r = fwd_in(A, cap, k, from, to, c, c, true) in fold@(b); r end
implement buf_rfind_byte(b, from, to, c) = case+ b of
  | @BUF(A, cap, len) => let val k = len val r = bwd_in(A, cap, k, from, to, c, c, true) in fold@(b); r end
implement buf_find_either(b, from, to, c1, c2) = case+ b of
  | @BUF(A, cap, len) => let val k = len val r = fwd_in(A, cap, k, from, to, c1, c2, true) in fold@(b); r end
implement buf_skip_either(b, from, to, c1, c2) = case+ b of
  | @BUF(A, cap, len) => let val k = len val r = fwd_in(A, cap, k, from, to, c1, c2, false) in fold@(b); r end
implement buf_rskip_either(b, from, to, c1, c2) = case+ b of
  | @BUF(A, cap, len) => let val k = len val r = bwd_in(A, cap, k, from, to, c1, c2, false) in fold@(b); r end

fun peek_in{l:addr}{n:nat}{m:nat | m <= n}(
  A: !arrayptr(byte, l, n+1), cap: int(n), len: int(m), i: int
) : [v:int | v >= ~1; v < 256] int(v) = let
  val k = airlock_int(i)
in
  if k >= 0 then
    (if k < len then byte_value(byte2int0(arrayptr_get_at(A, g1int2uint_int_size(k)))) else ~1)
  else ~1
end

implement buf_peek(b, i) = case+ b of
  | @BUF(A, cap, len) => let val k = len val r = peek_in(A, cap, k, i) in fold@(b); r end

fun byte_is_in{l:addr}{n:nat}{m:nat | m <= n}(
  A: !arrayptr(byte, l, n+1), cap: int(n), len: int(m), i: int, c: int
) : bool = let
  val k = airlock_int(i)
in
  if k >= 0 then
    (if k < len then byte2int0(arrayptr_get_at(A, g1int2uint_int_size(k))) = c else false)
  else false
end

implement buf_byte_is(b, i, c) = case+ b of
  | @BUF(A, cap, len) => let val k = len val r = byte_is_in(A, cap, k, i, c) in fold@(b); r end

(* [off, off+n) fits inside m: the offset and count are static facts. *)
fun fit{m:nat}(m: int(m), off0: int, n0: int): @(bool, [o,k:nat | o + k <= m] @(int(o), int(k))) = let
  val off = airlock_int(off0)
  val n = airlock_int(n0)
in
  if off >= 0 then
    (if off <= m then
      (if n >= 0 then
        (if n <= m - off then @(true, @(off, n)) else @(false, @(0, 0)))
       else @(false, @(0, 0)))
     else @(false, @(0, 0)))
  else @(false, @(0, 0))
end

fun eq_loop{l1,l2:addr}{n1,n2:nat}{m1,m2:nat}{ao,bo,k:nat | ao + k <= m1; bo + k <= m2; m1 <= n1; m2 <= n2} .<k>. (
  A1: !arrayptr(byte, l1, n1+1), A2: !arrayptr(byte, l2, n2+1), ao: int(ao), bo: int(bo), k: int(k)
) : bool =
  if k > 0 then let
    val x = byte2int0(arrayptr_get_at(A1, g1int2uint_int_size(ao)))
    val y = byte2int0(arrayptr_get_at(A2, g1int2uint_int_size(bo)))
  in
    if x = y then eq_loop{l1,l2}{n1,n2}{m1,m2}(A1, A2, ao + 1, bo + 1, k - 1) else false
  end else true

fun range_eq_in{l1,l2:addr}{n1,n2:nat}{m1,m2:nat | m1 <= n1; m2 <= n2}(
  A1: !arrayptr(byte, l1, n1+1), cap1: int(n1), len1: int(m1), ao: int,
  A2: !arrayptr(byte, l2, n2+1), cap2: int(n2), len2: int(m2), bo: int, n: int
) : bool = let
  val @(ok1, @(o1, k1)) = fit(len1, ao, n)
  val @(ok2, @(o2, k2)) = fit(len2, bo, n)
in
  if ok1 then
    (if ok2 then
      (if k1 = k2 then eq_loop{l1,l2}{n1,n2}{m1,m2}(A1, A2, o1, o2, k1) else false)
     else false)
  else false
end

implement buf_range_eq(a, ao, b, bo, n) = case+ a of
  | @BUF(A1, cap1, len1) => (case+ b of
    | @BUF(A2, cap2, len2) => let
        val k1 = len1
        val k2 = len2
        val r = range_eq_in(A1, cap1, k1, ao, A2, cap2, k2, bo, n)
      in fold@(b); fold@(a); r end)

fun lower_ascii(c: int): int = if c >= 65 then (if c <= 90 then c + 32 else c) else c

fun str_loop{l:addr}{n:nat}{m:nat}{o,k:nat | o + k <= m; m <= n} .<k>. (
  A: !arrayptr(byte, l, n+1), o: int(o), s: string, j: int, k: int(k), ci: bool
) : bool =
  if k > 0 then let
    val x = byte2int0(arrayptr_get_at(A, g1int2uint_int_size(o)))
    val y = c_str_byte(s, j)
    val same = (if ci then lower_ascii(x) = lower_ascii(y) else x = y)
  in
    if same then str_loop{l}{n}{m}(A, o + 1, s, j + 1, k - 1, ci) else false
  end else true

fun has_str_in{l:addr}{n:nat}{m:nat | m <= n}(
  A: !arrayptr(byte, l, n+1), cap: int(n), len: int(m), off: int, s: string, ci: bool
) : bool = let
  val @(ok, @(o, k)) = fit(len, off, c_strlen(s))
in
  if ok then str_loop{l}{n}{m}(A, o, s, 0, k, ci) else false
end

implement buf_has_str_at(b, off, s, ci) = case+ b of
  | @BUF(A, cap, len) => let val k = len val r = has_str_in(A, cap, k, off, s, ci) in fold@(b); r end

implement buf_terminate(b) = case+ b of
  | @BUF(A, cap, len) => let
      val () = arrayptr_set_at(A, g1int2uint_int_size(len), int2byte0(0))
    in fold@(b) end

fun push_str_loop{k:nat} .<k>. (b: &Buf >> _, s: string, j: int, k: int(k)): void =
  if k > 0 then let
    val () = buf_push(b, c_str_byte(s, j))
  in
    push_str_loop(b, s, j + 1, k - 1)
  end else ()

implement buf_push_cstr_range(b, s, from, to) = let
  val [sl:int] sl = airlock_int(c_strlen(s))
in
  if sl >= 0 then let
    val [lo:int] lo = clamp_to(sl, from)
    val [hi:int] hi = clamp_to(sl, to)
  in
    if lo < hi then push_str_loop(b, s, lo, hi - lo) else ()
  end else ()
end
