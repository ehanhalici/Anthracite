%{#
#include "mem.cats"
%}

(* Owned byte buffers. The linear Buf is the free-proof; the
   payload is released with mfree_gc exactly once. *)

(* Inside mem.dats the capacity is a static index of the arrayptr; here it is
   hidden. buf_get / buf_set / buf_get32 / buf_set32 check every offset and stop
   the process on an out-of-bounds one (no silent 0, no dropped write). *)
absviewtype Buf = ptr
(* The same owner with its capacity n as a static index (8th approved opaque
   owner). Byte and word offsets are proven < n by the type checker, so the
   bufn_* accessors have no run-time check and no failure path. Convert an
   owned Buf with buf_index_open / buf_index_close (no copy). *)
absviewtype BufN(n:int) = ptr
typedef Ix(n:int) = [k:nat | k < n] int(k)

fun mem_live(): int
fun buf_make(n: int): Buf
fun buf_free(b: Buf): void
fun buf_cap(b: !Buf): int
fun buf_len(b: !Buf): int
fun seen_buf(b: !Buf): void
fun seen_int(x: int): void
fun seen_uint(x: uint): void
fun buf_set_len(b: !Buf, n: int): void
fun buf_get(b: !Buf, i: int): int
fun buf_set(b: !Buf, i: int, v: int): void
fun buf_get32(b: !Buf, i: int): int
(* Parsers of untrusted bytes (image files): an offset outside [0, capacity)
   reads as 0 by contract, so a truncated header fails its own validation
   instead of stopping the process. Everything else uses the strict buf_get. *)
fun buf_get_or_zero(b: !Buf, i: int): int
fun buf_set32(b: !Buf, i: int, v: int): void

fun bufn_make{n:pos}(n: int(n)): BufN(n)
fun bufn_free{n:nat}(b: BufN(n)): void
fun buf_index_open(b: Buf): [n:nat] BufN(n)
fun buf_index_close{n:nat}(b: BufN(n)): Buf
fun bufn_capacity{n:nat}(b: !BufN(n)): int(n)
fun bufn_len{n:nat}(b: !BufN(n)): [m:nat | m <= n] int(m)
fun bufn_set_len{n:nat}(b: !BufN(n), len: natLte(n)): void
(* A byte is 0..255: the value is a static fact for the caller. *)
fun bufn_get{n:nat}{i:nat | i < n}(b: !BufN(n), i: int(i)): [v:nat | v < 256] int(v)
fun bufn_set{n:nat}{i:nat | i < n}(b: !BufN(n), i: int(i), v: int): void
fun bufn_get32{n:nat}{i:nat | 4*i+4 <= n}(b: !BufN(n), i: int(i)): int
fun bufn_set32{n:nat}{i:nat | 4*i+4 <= n}(b: !BufN(n), i: int(i), v: int): void
fun bufn_set_f32{n:nat}{i:nat | 4*i+4 <= n}(b: !BufN(n), i: int(i), v: float): void
(* Parse a dynamic offset once at the boundary: @(true, i) when 0 <= i < n,
   @(false, 0) otherwise; the caller tests the flag (parse, don't validate). *)
fun bufn_index{n:pos}(b: !BufN(n), i: int): @(bool, Ix(n))
(* Bytes are NUL-terminated within the allocation (the spare byte at n). *)
fun bufn_cstr{n:nat}(b: !BufN(n)): string
(* C ABI exit for C functions that fill the buffer (capacity passed with it). *)
fun bufn_ptr{n:nat}(b: !BufN(n)): ptr
(* Switch a buffer variable to its indexed view in place and back, so code that
   holds &Buf can use proven indices for a scope: no copy, no allocation. *)
fun buf_index_var(b: &Buf >> BufN(n)): #[n:nat] void
fun buf_unindex_var{n:nat}(b: &BufN(n) >> Buf): void
(* Grow an indexed owner so that need <= its new capacity m (never below the
   old one); the length and the bytes are kept. *)
fun bufn_reserve{n,k:nat}(b: &BufN(n) >> BufN(m), need: int(k)): #[m:nat | k <= m; n <= m] void
(* C ABI exit. Byte access goes through buf_get / buf_set / buf_cstr.
   Call buf_ptr only when a C function needs an address. *)
fun buf_ptr(b: !Buf): ptr
fun buf_cstr(b: !Buf): string
fun buf_ensure(b: &Buf >> _, n: int): void
fun buf_resize(b: &Buf >> _, n: int): void
fun buf_append(b: &Buf >> _, p: ptr, n: int): void
fun buf_push(b: &Buf >> _, v: int): void
fun buf_zero(b: !Buf): void
fun buf_set_f32(b: !Buf, i: int, v: float): void
fun buf_append_at(dst: &Buf >> _, src: !Buf, st: int, n: int): void
fun buf_copy_range(dst: !Buf, dst_off: int, src: !Buf, src_off: int, n: int): void
fun buf_move_within(b: !Buf, dst_off: int, src_off: int, n: int): void
fun buf_copy_to_ptr(src: !Buf, src_off: int, dst: ptr, dst_cap: int, dst_off: int, n: int): void
fun fs_read_buf(fd: int, b: !Buf, n: int): int
fun fs_write_buf(path: string, b: !Buf, n: int): int
fun dir_next_buf(d: ptr, name: !Buf, namemax: int, isdir: &int >> _): int
fun fs_vfs_buf(path: string, dst: !Buf, dstmax: int): void
fun c_cwd_buf(dst: !Buf, n: int): int
fun c_fc_font_buf(dst: !Buf, n: int): int
fun c_fc_arabic_font_buf(dst: !Buf, n: int): int

fun mem_byte(p: ptr, n: int, i: int): int = "mac#anth_mem_byte"
fun mem_set_byte(p: ptr, n: int, i: int, v: int): void = "mac#anth_mem_set_byte"
fun mem_i32(p: ptr, n: int, i: int): int = "mac#anth_mem_i32"
fun mem_set_i32(p: ptr, n: int, i: int, v: int): void = "mac#anth_mem_set_i32"
fun mem_set_f32(p: ptr, n: int, i: int, v: float): void = "mac#anth_mem_set_f32"
fun mem_ptr_at(p: ptr, n: int, i: int): ptr = "mac#anth_ptr_at"
fun ptr_string(p: ptr): string = "mac#anth_ptr_string"
fun u_zero(): uint
fun u_of(n: int): uint
fun anth_iand(a: int, n: int): int
fun anth_bit(a: int, m: int): int
fun anth_u32(hi: int, lo: int): int
fun anth_ms(a: lint, b: lint): int
fun anth_i2lint(n: int): lint
fun anth_i2sz(n: int): size_t
fun anth_d2f(d: double): float
fun anth_u2i(v: uint): int
