%{#
#include "mem.cats"
%}

staload "foundation/int_kinds.sats"
staload "foundation/arith.sats"

(* Owned byte buffers. The linear Buf is the free-proof; the
   payload is released with mfree_gc exactly once. *)

(* Every capacity and length is a size (Sz, <= SZ_MAX = 2^30 - 1, foundation/arith.sats): the
   results below state it, so a caller adds two of them without an overflow test. A request
   past SZ_MAX (an allocation, a growth, an append) is refused in one place in mem.dats: it
   logs event=mem_capacity status=failed requested=<bytes> limit=1073741823 and ends the
   process, as running out of memory does (tools/lint/tcb.toml, memory_exhaustion).

   Inside mem.dats the capacity is a static index of the arrayptr; here it is
   hidden. There is no dynamic-offset accessor: bytes and words are read and
   written through BufN (proven offsets) or the total scan primitives below. *)
absviewtype Buf = ptr
(* The same owner with its capacity n as a static index (8th approved opaque
   owner). Byte and word offsets are proven < n by the type checker, so the
   bufn_* accessors have no run-time check and no failure path. Convert an
   owned Buf with buf_index_open / buf_index_close (no copy). *)
absviewtype BufN(n:int) = ptr
typedef Ix(n:int) = [k:nat | k < n] int(k)

(* The calling thread's live bytes: never negative (its frees only lower what it allocated). *)
fun mem_live():<1> [n:nat] int(n)
fun buf_make{k:int}(n: int(k)): Buf
fun buf_free(b: Buf): void
fun buf_cap(b: !Buf):<> Sz
fun buf_len(b: !Buf):<> Sz
fun seen_buf(b: !Buf):<> void
fun seen_int(x: int):<> void
fun seen_uint(x: uint):<> void
(* Set the length when 0 <= n <= capacity (true); otherwise the length is
   unchanged and the result is false. *)
fun buf_set_len_checked{k:int}(b: !Buf, n: int(k)):<!wrt> bool
fun buf_clear(b: !Buf):<!wrt> void
(* length := capacity *)
fun buf_fill(b: !Buf):<!wrt> void
(* length := the bytes before the first NUL (at most the capacity: the spare
   byte past the capacity is always NUL), for C functions that fill a C string. *)
fun buf_trim_nul(b: !Buf):<!wrt> void
(* Shorten to n bytes; a length already at most n is kept (never grows). *)
fun buf_truncate{k:nat}(b: !Buf, n: int(k)):<!wrt> void
(* An owned copy of src: same length, same bytes, capacity max(cap(src), floor). *)
fun buf_clone{k:int}(src: !Buf, floor: int(k)):<1> Buf
(* Grow to hold n bytes and set the length to n; n is a natural number by its type. *)
fun buf_extend{k:nat}(b: &Buf >> _, n: int(k)):<1> void

fun bufn_make{n:pos}(n: int(n)):<1> BufN(n)
fun bufn_free{n:nat}(b: BufN(n)):<1> void
fun buf_index_open(b: Buf):<> [n:nat | n <= SZ_MAX] BufN(n)
fun buf_index_close{n:nat}(b: BufN(n)):<> Buf
fun bufn_capacity{n:nat}(b: !BufN(n)):<> [n <= SZ_MAX] int(n)
fun bufn_len{n:nat}(b: !BufN(n)):<> [m:nat | m <= n; m <= SZ_MAX] int(m)
fun bufn_set_len{n:nat}(b: !BufN(n), len: natLte(n)):<!wrt> void
(* A byte is 0..255: the value is a static fact for the caller. *)
fun bufn_get{n:nat}{i:nat | i < n}(b: !BufN(n), i: int(i)):<> [v:nat | v < 256] int(v)
fun bufn_set{n:nat}{i:nat | i < n}(b: !BufN(n), i: int(i), v: int):<!wrt> void
(* The 32-bit word as stored (bytes written by bufn_set32 or by C): one load through mem_i32, whose
   C int is a 32-bit int (tools/lint/tcb.toml, c_int_is_32_bits), so the word is an I32 by its type.
   A word with the top bit set reads negative; what it means belongs to the caller. *)
fun bufn_get32{n:nat}{i:nat | 4 * i + 4 <= n}(b: !BufN(n), i: int(i)):<> I32
fun bufn_set32{n:nat}{i:nat | 4 * i + 4 <= n}(b: !BufN(n), i: int(i), v: int):<!wrt> void
fun bufn_set_f32{n:nat}{i:nat | 4 * i + 4 <= n}(b: !BufN(n), i: int(i), v: float):<!wrt> void
(* C ABI exit for C functions that fill the buffer (capacity passed with it). *)
fun bufn_ptr{n:nat}(b: !BufN(n)):<> ptr
(* Switch a buffer variable to its indexed view in place and back, so code that
   holds &Buf can use proven indices for a scope: no copy, no allocation. *)
fun buf_index_var(b: &Buf >> BufN(n)):<> #[n:nat | n <= SZ_MAX] void
fun buf_unindex_var{n:nat}(b: &BufN(n) >> Buf):<> void
(* The same switch on a borrowed owner (a !Buf argument): a function that borrows the
   buffer indexes it for a scope and hands it back as it got it. *)
fun buf_index_borrow(b: !Buf >> BufN(n)):<> #[n:nat | n <= SZ_MAX] void
fun buf_unindex_borrow{n:nat}(b: !BufN(n) >> Buf):<> void
(* Grow an indexed owner so that need <= its new capacity m (never below the
   old one); the length and the bytes are kept. A need past SZ_MAX ends the process. *)
fun bufn_reserve{n,k:nat}(
    b: &BufN(n) >> BufN(m),
    need: int(k)
):<1> #[m:nat | k <= m; n <= m; m <= SZ_MAX] void

(* ---- proven range copies ----
   Each range is stated in the type, o + k <= capacity, for the source and the destination,
   so a copy never leaves either allocation: no run-time range test, no rejection path, no
   silent clamp. Bytes past a length are the zeroed or earlier-written bytes of the allocation;
   the lengths are not changed. The ranges may overlap (memmove). *)
(* The k bytes at s_off of src to d_off of dst. *)
fun bufn_copy{n,m:nat}{d,s,k:nat | d + k <= n; s + k <= m}(
    dst: !BufN(n),
    d_off: int(d),
    src: !BufN(m),
    s_off: int(s),
    k: int(k)
):<!wrt> void
(* The k bytes at s_off to d_off of the same buffer. *)
fun bufn_move{n:nat}{d,s,k:nat | d + k <= n; s + k <= n}(
    b: !BufN(n),
    d_off: int(d),
    s_off: int(s),
    k: int(k)
):<!wrt> void
(* Append the k bytes at s_off of src to dst (buf_append: dst grows as needed). *)
fun buf_append_range{m:nat}{s,k:nat | s + k <= m}(
    dst: &Buf >> _,
    src: !BufN(m),
    s_off: int(s),
    k: int(k)
):<1> void
(* Append every byte of src; an empty src appends nothing (dst keeps its storage). *)
fun buf_append_whole{m:nat}(dst: &Buf >> _, src: !BufN(m)):<1> void

(* ---- typed arrays ----
   An arrayptr of n elements is charged to mem_live like a Buf payload: n * sizeof(a) bytes to
   the allocating thread, given back when it is released (whichever thread releases it). Make,
   grow and release typed arrays only through these; the templates are implemented in
   src/mem_array.hats, which the unit that uses them includes. A release takes the element
   count at the array's own static size, so the bytes given back are the bytes charged, and the
   arrayptr is linear: code that forgets the release does not type-check. The bytes of one
   array are a size too: more than SZ_MAX ends the process like a Buf request does. *)
fun{a:t@ype} mem_array_make_elt{n:int}(n: size_t(n), x: a): [l:addr] arrayptr(a, l, n)
fun{a:vt@ype} mem_array_make_list_vt{n:nat}(
    n: int(n),
    xs: list_vt(a, n)
):<1> [l:addr] arrayptr(a, l, n)
(* n elements, element i holding i. *)
fun{} mem_array_make_range{n:nat}(n: int(n)):<1> [l:addr] arrayptr(intBtw(0, n), l, n)
fun{a:t@ype} mem_array_free{l:addr}{n:int}(A: arrayptr(a, l, n), n: size_t(n)): void
(* The uninitialized form, for owners that keep the array view and the pointer apart. *)
fun{a:vt@ype} mem_array_ptr_alloc{n:int}(
    n: size_t(n)
):<1> [l:agz] (array_v(a?, l, n), mfree_gc_v(l) | ptr(l))
fun{a:vt@ype} mem_array_ptr_free{l:addr}{n:int}(
    pf: array_v(a?, l, n), pfgc: mfree_gc_v(l) | p: ptr(l),
    n: size_t(n)
):<1> void
(* The n elements copied into a new array of m elements, the rest x; the old array is
   released. *)
fun{a:t@ype} mem_array_grow{l:addr}{n,m:nat | n <= m}(
    A: arrayptr(a, l, n),
    n: size_t(n),
    m: size_t(m),
    x: a
):<1> [l2:addr] arrayptr(a, l2, m)
(* For mem_array.hats only. The bytes of an array are admitted there (mem_array_bytes): n is
   compared with SZ_MAX / sizeof(a) before the product is formed, so the product taken is at
   most SZ_MAX whatever n and the element size are (no unsigned wrap), and the division is by
   the instance's constant size (it folds at compile time). The charge and the refund take
   those admitted bytes; a request past SZ_MAX goes to mem_array_refused, which logs it and
   stops the process before anything is allocated (it never returns). *)
fun mem_array_charge(bytes: int):<1> void
fun mem_array_refund(bytes: int):<1> void
fun mem_array_refused(n: size_t, elt: size_t):<1> Sz

(* C ABI exit. Byte access goes through BufN, the scan primitives or buf_cstr.
   Call buf_ptr only when a C function needs an address. *)
fun buf_ptr(b: !Buf):<> ptr
fun buf_cstr(b: !Buf):<> string
fun buf_ensure{k:int}(b: &Buf >> _, n: int(k)):<1> void
fun buf_resize{k:int}(b: &Buf >> _, n: int(k)):<1> void
fun buf_append{k:nat}(b: &Buf >> _, p: ptr, n: int(k)):<1> void
fun buf_push(b: &Buf >> _, v: int):<1> void
fun buf_zero(b: !Buf):<!wrt> void
(* The copies below take an untyped range and test it at run time (buf_append_at in ATS, the
   rest in mem.cats, which copies nothing for a range that does not fit). They remain for
   callers whose offsets are not typed yet; new code uses the proven copies above
   (bufn_copy, bufn_move, buf_append_range). *)
(* Append the bytes [st, st+n) of src. The range is read only when it lies inside src's
   capacity (0 <= st, 0 <= n, st + n <= capacity; bytes past the length are the zeroed or
   earlier-written bytes of the allocation). Any other range copies nothing, leaves dst as
   it was and logs event=buf_append_at status=rejected reason=negative_start|negative_count|
   past_capacity fallback=nothing_copied; n = 0 is a no-op wherever st lies. *)
fun buf_append_at{s,k:int}(dst: &Buf >> _, src: !Buf, st: int(s), n: int(k)):<1> void
fun buf_copy_range(dst: !Buf, dst_off: int, src: !Buf, src_off: int, n: int):<!wrt> void
fun buf_copy_to_ptr(
    src: !Buf,
    src_off: int,
    dst: ptr,
    dst_cap: int,
    dst_off: int,
    n: int
):<!wrt> void

(* A stored byte read back as an int is 0..255 by the C conversion rules. *)
fun byte_nat(b: byte):<> [v:nat | v < 256] int(v) = "mac#anth_byte_nat"
(* The low byte of an int / of a uint: the prelude's own C cast (atspre_int2byte, atspre_uint2byte, the
   functions behind int2byte0 / uint2byte0), declared without effects here because the prelude's
   int2byte0 / uint2byte0 carry no effect annotation; the writers below are :<!wrt> through them. *)
fun byte_of_int(v: int):<> byte = "mac#atspre_int2byte"
fun byte_of_uint(u: uint):<> byte = "mac#atspre_uint2byte"
(* The word read by a C int: 32 bits (tools/lint/tcb.toml, c_int_is_32_bits), so an I32. *)
fun mem_i32(p: ptr, n: int, i: int):<> I32 = "mac#anth_mem_i32"
fun mem_set_i32(p: ptr, n: int, i: int, v: int):<!wrt> void = "mac#anth_mem_set_i32"
fun mem_set_f32(p: ptr, n: int, i: int, v: float):<!wrt> void = "mac#anth_mem_set_f32"
fun ptr_string(p: ptr):<> string = "mac#anth_ptr_string"
fun u_zero():<> uint
fun u_of(n: int):<> uint
(* Bitwise and of two ints: negative when both operands are (StoredWord: the bit pattern, not a count). *)
fun anth_iand(a: int, n: int):<> StoredWord
(* 1 when any bit of m is set in a, else 0. *)
fun anth_bit(a: int, m: int):<> [r:nat | r <= 1] int(r)
fun anth_i2lint(n: int):<> lint
fun anth_d2f(d: double):<> float
(* A uint that is nonzero and fits an int: a valid GL object name (texture_is_valid). *)
fun u_is_positive_int(v: uint):<> bool

(* ---- total range scans over the logical bytes [0, len) ----
   The bounds are clamped, never trusted: a range that is empty, negative or
   past the length is simply empty. Every loop is proven in mem.dats with a
   real metric against the owner's static length, so callers need no index
   check and the scans have no failure path. The result is ~1 (no byte of the
   range matches) or an index r with from <= r < to (and r < len). *)
fun buf_find_byte{f,t:int}(
    b: !Buf,
    from: int(f),
    to: int(t),
    c: int
):<> [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r)
(* The last such index. *)
fun buf_rfind_byte{f,t:int}(
    b: !Buf,
    from: int(f),
    to: int(t),
    c: int
):<> [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r)
(* First byte of the range that is c1 or c2 / that is neither c1 nor c2. *)
fun buf_find_either{f,t:int}(
    b: !Buf,
    from: int(f),
    to: int(t),
    c1: int,
    c2: int
):<> [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r)
fun buf_skip_either{f,t:int}(
    b: !Buf,
    from: int(f),
    to: int(t),
    c1: int,
    c2: int
):<> [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r)
(* The last byte of the range that is neither c1 nor c2. *)
fun buf_rskip_either{f,t:int}(
    b: !Buf,
    from: int(f),
    to: int(t),
    c1: int,
    c2: int
):<> [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r)
(* The byte at i, or ~1 when i is outside [0, len): the absent case is a value
   the caller must handle, never a silent 0. *)
fun buf_peek{i:int}(b: !Buf, i: int(i)):<> [v:int | v >= ~1; v < 256] int(v)
(* True iff 0 <= i < len and the byte at i is c (false outside the length: the
   byte does not exist, so it is not c). *)
fun buf_byte_is{i:int}(b: !Buf, i: int(i), c: int):<> bool
(* True iff both ranges [ao, ao+n) of a and [bo, bo+n) of b lie inside the
   lengths and hold the same bytes; false when either range does not fit. *)
fun buf_range_eq{x,y,k:int}(a: !Buf, ao: int(x), b: !Buf, bo: int(y), n: int(k)):<> bool
(* True iff the whole string s lies inside the length at offset off and equals
   the bytes there; the _ci form compares ASCII letters without case. *)
fun buf_has_str_at{o:int}(b: !Buf, off: int(o), s: string):<1> bool
fun buf_has_str_at_ci{o:int}(b: !Buf, off: int(o), s: string):<1> bool
(* Store the NUL terminator at index len (inside the allocation: the
   allocation holds capacity + 1 bytes), so buf_cstr reads the logical bytes. *)
fun buf_terminate(b: !Buf):<!wrt> void
(* Append the bytes of s in [from, min(to, strlen s)) (clamped like the scans). *)
fun buf_push_cstr_range{f,t:int}(b: &Buf >> _, s: string, from: int(f), to: int(t)):<1> void
(* Append the bytes of s before its NUL. *)
fun buf_push_cstr(b: &Buf >> _, s: string):<1> void
(* The bytes of s before its NUL, counted by walking s (no length is taken from C); a string
   longer than SZ_MAX counts as SZ_MAX (clamp: no C string the program reads is that long). *)
fun cstr_len(s: string):<1> [n:nat | n <= SZ_MAX] int(n)
