#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/units.hats"

staload "mem.sats"
staload "airlock.sats"
staload "mem_c.sats"
staload "os/cstr.sats"
#include "foundation/checked_ix.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict): a
   capacity is a size (<= SZ_MAX), so the offsets built from it need no run-time test. *)
#include "foundation/arith_strict.hats"

staload "core_runtime/kernel/thread_stats.sats"

macdef mem_note_alloc(n) = thread_stats_alloc(,(n))
(* After the block went back to the allocator (see thread_stats_freed). *)
macdef mem_note_freed(n) = thread_stats_freed(,(n))

(* The buffer owns an arrayptr: the byte view and the free-proof travel
   together. The arrayptr holds n + 1 bytes for capacity n: the extra byte stays 0, so
   a full buffer (len = n) still reaches C as a terminated string (BUG-040). The capacity is a
   size (n <= SZ_MAX: every request is admitted by size_admit below). Every index check below
   is discharged by the type checker. *)
datavtype Buf_(int) =
    | {l:addr}{n:nat | n <= SZ_MAX} BUF(n) of (
          arrayptr(byte, l, n + 1),
          int(n),
          [m:nat | m <= n] int(m)
      )

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absviewtype). Kanit disi cast veya ham C yoktur. *)
assume Buf = [n:nat | n <= SZ_MAX] Buf_(n)
(* 8th approved owner: the indexed view of the same representation. *)
assume BufN(n) = Buf_(n)

(* little-endian 32-bit word at byte offset 4*i (x86 native layout) *)

fun word_get_at{l:addr}{n:nat | n <= SZ_MAX}{i:nat | 4 * i + 4 <= n}(
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    i: int(i)
): int = let
    val b0 = g0int2uint_int_uint(byte2int0(arrayptr_get_at(A, g1int2uint_int_size(4 * i))))
    val b1 = g0int2uint_int_uint(byte2int0(arrayptr_get_at(A, g1int2uint_int_size(4 * i + 1))))
    val b2 = g0int2uint_int_uint(byte2int0(arrayptr_get_at(A, g1int2uint_int_size(4 * i + 2))))
    val b3 = g0int2uint_int_uint(byte2int0(arrayptr_get_at(A, g1int2uint_int_size(4 * i + 3))))
    val w = g0uint_lor(
        g0uint_lor(b0, g0uint_lsl(b1, 8)),
        g0uint_lor(g0uint_lsl(b2, 16), g0uint_lsl(b3, 24))
    )
in
    g0uint2int_uint_int(w)
end

fun word_put_at{l:addr}{n:nat | n <= SZ_MAX}{i:nat | 4 * i + 4 <= n}(
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    i: int(i),
    v: int
): void = let
    val u = g0int2uint_int_uint(v)
    val () = arrayptr_set_at(A, g1int2uint_int_size(4 * i), uint2byte0(u))
    val () = arrayptr_set_at(A, g1int2uint_int_size(4 * i + 1), uint2byte0(g0uint_lsr(u, 8)))
    val () = arrayptr_set_at(A, g1int2uint_int_size(4 * i + 2), uint2byte0(g0uint_lsr(u, 16)))
    val () = arrayptr_set_at(A, g1int2uint_int_size(4 * i + 3), uint2byte0(g0uint_lsr(u, 24)))
in
end

(* ---- size admission: the one place a request past SZ_MAX is refused ---- *)

(* Never built: the type of the value anth_die_box claims on the path that never returns,
   which states k <= SZ_MAX there. *)
datavtype SizeAdmitted(int) =
    | {k:int | k <= SZ_MAX} SIZE_ADMITTED(k)

(* The refusal is logged and the process ends, as when the arena runs out of memory
   (tools/lint/tcb.toml, memory_exhaustion): a size past SZ_MAX is never allocated. The line
   goes to stderr, which is not buffered, so it is written before the abort. *)
fun capacity_refused{k:int}(requested: size_t): SizeAdmitted(k) = let
    val () =
        prerrln!("event=mem_capacity status=failed requested=", requested, " limit=", SZ_MAX_VALUE)
in
    anth_die_box{SizeAdmitted(k)}()
end

fun size_refused{k:nat}(k: int(k)): [k <= SZ_MAX] void = let
    val+ ~SIZE_ADMITTED() = capacity_refused{k}(i2sz(k))
in
    ()
end

fun size_admit{k:nat}(k: int(k)): [k <= SZ_MAX] void =
    if k <= SZ_MAX_VALUE then () else size_refused(k)

(* A requested capacity: at least 1 (a request below 1 asks for the smallest buffer). *)
fun admit_capacity(n0: int): [m:pos | m <= SZ_MAX] int(m) =
    if n0 >= 1 then let
        val k = airlock_pos(n0)
        val () = size_admit(k)
    in
        k
    end else
        1

(* ---- typed arrays (mem_array.hats): charged and refunded in bytes ---- *)

(* The bytes of a refused request for the log: the exact product, or the largest size_t when
   the product does not fit one (the request is past every limit either way). elt > 0. *)
fun requested_bytes(n: size_t, elt: size_t): size_t = let
    val size_limit = g0uint_lnot_size(i2sz(0))
in
    if n <= size_limit / elt then
        n * elt
    else
        size_limit
end

(* mem_array_bytes (mem_array.hats) found n elements of elt bytes past SZ_MAX: refused before
   anything is allocated. *)
implement mem_array_refused(n, elt) = let
    val+ ~SIZE_ADMITTED() = capacity_refused{0}(requested_bytes(n, elt))
in
    0
end

(* Live bytes only: the Buf allocation counters (and the performance budgets on them) stay
   about Buf payload (thread_stats_charge). *)
implement mem_array_charge(bytes) = thread_stats_charge(bytes)

(* Called right after the arena took the block back (see thread_stats_freed). *)
implement mem_array_refund(bytes) = thread_stats_release(bytes)

(* ---- construction / destruction ---- *)

fun make_pos{n:pos | n <= SZ_MAX}(n: int(n)): Buf_(n) = let
    val (pf, pfgc | p) = malloc_gc(i2sz(n + 1))
    (* memset returns its destination, p itself: nothing to check *)
    val _ = c_memset(p, 0, g1int2uint_int_size(n + 1))
    val () = mem_note_alloc(n)
    val A = arrayptr_encode(b0ytes2bytes_v(pf), pfgc | p)
in
    BUF(A, n, 0)
end

fun grow_target{a,b:nat | b >= 1; a <= SZ_MAX; b <= SZ_MAX}(
    a: int(a),
    b: int(b)
): [c:pos | a <= c; b <= c; c <= SZ_MAX] int(c) = if a > b then a else b

(* The capacity a growth to need asks for: at least double the old one (buf_ensure's
   policy), at most SZ_MAX, never below need. *)
fun grow_to{c,k:nat | c <= SZ_MAX; k <= SZ_MAX}(
    cap: int(c),
    need: int(k)
): [m:pos | k <= m; c <= m; m <= SZ_MAX] int(m) = let
    val twice = 2 * cap
in
    if twice > SZ_MAX_VALUE then
        SZ_MAX_VALUE
    else if twice > need then
        twice
    else if need >= 1 then
        need
    else
        1
end

fun len_clamp{a,b:nat}(a: int(a), b: int(b)): [c:nat | c <= b] int(c) = if a < b then a else b

fun resize_pos{c:nat}{n:pos | n <= SZ_MAX}(b: &Buf_(c) >> Buf_(n), n: int(n)): void = let
    val+ ~BUF(A, cap, len) = b
    val (pf, pfgc | p) = malloc_gc(i2sz(n + 1))
    (* memset and memcpy return their destination, p itself: nothing to check *)
    val _ = c_memset(p, 0, g1int2uint_int_size(n + 1))
    val ncopy: int = (if cap < n then cap else n): int
    (* the same destination p *)
    val _ = c_memcpy(p, arrayptr2ptr(A), g0int2uint_int_size(ncopy))
    val () = arrayptr_free(A)
    val () = mem_note_freed(cap)
    val () = mem_note_alloc(n)
    val len2 = len_clamp(len, n)
    val A2 = arrayptr_encode(b0ytes2bytes_v(pf), pfgc | p)
in
    b := BUF(A2, n, len2)
end

(* Every growth past the current capacity: need is admitted (past SZ_MAX the process stops)
   and the new capacity is at least double the old one (buf_ensure's policy), at most SZ_MAX,
   never below need. One shared function for bufn_reserve, buf_ensure and buf_resize, so the
   callers' fast paths (need <= capacity) stay a compare and a return. *)
fun grow_buffer{c:nat | c <= SZ_MAX}{k:nat}(
    b: &Buf_(c) >> Buf_(m),
    cap: int(c),
    need: int(k)
): #[m:pos | k <= m; c <= m; m <= SZ_MAX] void = let
    val () = size_admit(need)
in
    resize_pos(b, grow_to(cap, need))
end

(* ---- public API ---- *)

implement buf_make(n0) = make_pos(admit_capacity(n0))

implement buf_free(b) = let
    val+ ~BUF(A, cap, len) = b
    val () = arrayptr_free(A)
in
    mem_note_freed(cap)
end

implement buf_cap(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val c = cap
        in
            fold@(b);
            c
        end

implement buf_len(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = len
        in
            fold@(b);
            k
        end

(* seen_*: the definition of the explicit "result deliberately not used" marker; nothing to decide. *)
implement seen_int(x) = if x >= 0 then () else ()

(* marker definition *)
implement seen_uint(x) =
    (* forwards to seen_int: the same marker, no result *)
    seen_int(anth_u2i(x))

(* marker definition *)
implement seen_buf(b) =
    (* forwards the length to seen_int: the same marker, no result *)
    seen_int(buf_len(b))

(* The length never exceeds the capacity (it is stored as an int(m) with
   m <= n), so bufn_len hands that bound to its callers. A dynamic length is
   accepted only when 0 <= v <= cap; otherwise the length stays unchanged and
   the caller learns it from the result. *)
fun length_put{n:nat}(cap: int(n), len: &([m:nat | m <= n] int(m)) >> _, v: int): bool = let
    val k = airlock_int(v)
in
    if k >= 0 then (
        if k <= cap then let
            val () = len := k
        in
            true
        end else
            false
    ) else
        false
end

implement buf_set_len_checked(b, n) =
    case+ b of
    | @BUF(A, cap, len) => let
            val ok = length_put(cap, len, n)
        in
            fold@(b);
            ok
        end

(* Length zero is within every capacity: no check, no failure. *)
implement buf_clear(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val () = len := 0
        in
            fold@(b)
        end

(* The full capacity is within the capacity. *)
implement buf_fill(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val () = len := cap
        in
            fold@(b)
        end

implement buf_ptr(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val q = arrayptr2ptr(A)
        in
            fold@(b);
            q
        end

(* The spare byte at index cap is zeroed at allocation and never written (every
   write is checked against cap), so the bytes reach C terminated within the
   allocation even when the buffer is full (BUG-040). *)
implement buf_cstr(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val s = ptr_string(arrayptr2ptr(A))
        in
            fold@(b);
            s
        end

(* An exact capacity (it may shrink): admitted, never grown past n0. *)
implement buf_resize(b, n0) =
    if n0 >= 1 then
        resize_pos(b, admit_capacity(n0))
    else
        ()

implement buf_ensure(b, n) =
    case+ b of
    | @BUF(A, cap, len) => let
            val c = cap
            prval () = fold@(b)
        in
            if c >= n then
                ()
            else
                grow_buffer(b, c, admit_capacity(n))
        end

(* Append and push grow the indexed view first (bufn_reserve states the new
   capacity), so the terminator and the pushed byte are proven stores. The
   appended length is a natural number by its type. *)
fun clone_target{n:nat | n <= SZ_MAX}(
    c0: int(n),
    floor: int
): [c:pos | n <= c; c <= SZ_MAX] int(c) = grow_target(c0, admit_capacity(floor))

(* The whole capacity c0 of src lies inside the copy's capacity (c0 <= target): a proven
   copy, and the length l0 <= c0 fits the copy too. *)
implement buf_clone(src, floor) =
    case+ src of
    | @BUF(A, cap, len) => let
            val c0 = cap
            val l0 = len
            prval () = fold@(src)
            val d = make_pos(clone_target(c0, floor))
            val () = bufn_copy(d, 0, src, 0, c0)
            val () = bufn_set_len(d, l0)
        in
            buf_index_close(d)
        end

fun length_cut{n,k:nat}(
    cap: int(n),
    len: &([m:nat | m <= n] int(m)) >> [m:nat | m <= n] int(m),
    v: int(k)
): void = let
    val l = len
in
    if l > v then len := v else ()
end

implement buf_truncate{k}(b, n) =
    case+ b of
    | @BUF(A, cap, len) => let
            val () = length_cut(cap, len, n)
        in
            fold@(b)
        end

fun nul_scan{l:addr}{n:nat | n <= SZ_MAX}{i:nat | i <= n} .<n-i>. (
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    i: int(i)
): [k:nat | k <= n] int(k) =
    if i < cap then (
        if byte2int0(arrayptr_get_at(A, g1int2uint_int_size(i))) = 0 then
            i
        else
            nul_scan(A, cap, i + 1)
    ) else
        cap

implement buf_trim_nul(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = nul_scan(A, cap, 0)
            val () = len := k
        in
            fold@(b)
        end

implement buf_extend{k}(b, n) = let
    val () = buf_index_var(b)
    val () = bufn_reserve(b, n)
    val () = bufn_set_len(b, n)
in
    buf_unindex_var(b)
end

(* Both m and n are sizes (n is admitted first), so m + n + 1 fits an int. *)
implement buf_append{k}(b, p, n) = let
    val () = size_admit(n)
    val () = buf_index_var(b)
    val m = bufn_len(b)
    val () = bufn_reserve(b, m + n + 1)
    val () = bufn_set_len(b, m + n)
    val () = bufn_set(b, m + n, 0)
    val () =
        if n > 0 then let
            (* memcpy returns its destination, already known: nothing to check *)
            val _ = c_memcpy(ptr_add<byte>(bufn_ptr(b), m), p, g0int2uint_int_size(n))
        in
        end else
            ()
in
    buf_unindex_var(b)
end

implement buf_push(b, v) = let
    val () = buf_index_var(b)
    val m = bufn_len(b)
    val () = bufn_reserve(b, m + 2)
    val () = bufn_set(b, m, v)
    val () = bufn_set_len(b, m + 1)
in
    buf_unindex_var(b)
end

implement buf_zero(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            (* memset returns its destination, the array itself: nothing to check *)
            val _ = c_memset(arrayptr2ptr(A), 0, g0int2uint_int_size(cap))
            val () = len := 0
        in
            fold@(b)
        end

implement buf_copy_range(dst, dst_off, src, src_off, n) =
    if n > 0 then let
        val dcap = buf_cap(dst)
        val scap = buf_cap(src)
        val dp = buf_ptr(dst)
        val sp = buf_ptr(src)
        val () = anth_buf_copy_c(dp, dcap, dst_off, sp, scap, src_off, n)
    in
    end else
        ()

implement buf_move_within(b, dst_off, src_off, n) =
    if n > 0 then let
        val cap = buf_cap(b)
        val p = buf_ptr(b)
        val () = anth_buf_copy_c(p, cap, dst_off, p, cap, src_off, n)
    in
    end else
        ()

implement buf_copy_to_ptr(src, src_off, dst, dst_cap, dst_off, n) =
    if n > 0 then let
        val scap = buf_cap(src)
        val sp = buf_ptr(src)
        val () = anth_copy_to_ptr_c(sp, scap, src_off, dst, dst_cap, dst_off, n)
    in
    end else
        ()

implement mem_live() = checked_nat("mem_live", thread_stats_live())

implement u_zero() = g0int2uint_int_uint(0)

implement u_of(n) =
    if n < 0 then
        g0int2uint_int_uint(0)
    else
        g0int2uint_int_uint(n)

implement anth_iand(a, n) =
    g0uint2int_uint_int(g0uint_land(g0int2uint_int_uint(a), g0int2uint_int_uint(n)))

implement anth_bit(a, m) =
    if g0uint2int_uint_int(g0uint_land(g0int2uint_int_uint(a), g0int2uint_int_uint(m))) <> 0 then
        1
    else
        0

(* The difference of b > a as an unsigned word is exact (it lies below 2^64), so no signed
   subtraction can overflow; the quotient is compared before it narrows to an int. *)
fun elapsed_ms(a: lint, b: lint): ulint =
    if b > a then
        (g0int2uint_lint_ulint(b) - g0int2uint_lint_ulint(a)) / 1000000ul
    else
        0ul

implement anth_ms(a, b) = let
    val d = elapsed_ms(a, b)
in
    if d > 2147483647ul then
        SIGNED_INT_MAX_VALUE
    else
        checked_nat("anth_ms", g0uint2int_uint_int(g0uint2uint_ulint_uint(d)))
end

implement anth_i2lint(n) = g0int2int_int_lint(n)

implement anth_d2f(d) = g0float2float_double_float(d)

implement anth_u2i(v) =
    if v > 2147483647u then
        0
    else
        checked_nat("anth_u2i", g0uint2int_uint_int(v))

(* ---- indexed owner (BufN) ---- *)

implement bufn_make(n) = let
    val () = size_admit(n)
in
    make_pos(n)
end

implement bufn_free(b) = buf_free(buf_index_close(b))

implement buf_index_open(b) = b

(* The match states the capacity bound the hidden Buf carries (the constructor's guard). *)
implement buf_index_close(b) = let
    val+ @BUF(A, cap, len) = b
    prval () = fold@(b)
in
    b
end

implement bufn_capacity(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val c = cap
        in
            fold@(b);
            c
        end

implement bufn_len(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = len
        in
            fold@(b);
            k
        end

implement bufn_set_len(b, n) =
    case+ b of
    | @BUF(A, cap, len) => let
            val () = len := n
        in
            fold@(b)
        end

implement bufn_get(b, i) =
    case+ b of
    | @BUF(A, cap, len) => let
            val c = byte_nat(arrayptr_get_at(A, g1int2uint_int_size(i)))
        in
            fold@(b);
            c
        end

implement bufn_set(b, i, v) =
    case+ b of
    | @BUF(A, cap, len) => let
            val () = arrayptr_set_at(A, g1int2uint_int_size(i), int2byte0(v))
        in
            fold@(b)
        end

implement bufn_get32(b, i) =
    case+ b of
    | @BUF(A, cap, len) => let
            val c = word_get_at(A, cap, i)
        in
            fold@(b);
            c
        end

implement bufn_set32(b, i, v) =
    case+ b of
    | @BUF(A, cap, len) => let
            val () = word_put_at(A, cap, i, v)
        in
            fold@(b)
        end

implement bufn_set_f32(b, i, v) =
    case+ b of
    | @BUF(A, cap, len) => let
            val () = mem_set_f32(arrayptr2ptr(A), cap, i, v)
        in
            fold@(b)
        end

implement bufn_cstr(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val s = ptr_string(arrayptr2ptr(A))
        in
            fold@(b);
            s
        end

implement bufn_ptr(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val q = arrayptr2ptr(A)
        in
            fold@(b);
            q
        end

implement buf_index_var(b) = ()

implement buf_unindex_var(b) = let
    val+ @BUF(A, cap, len) = b
    prval () = fold@(b)
in
end

implement buf_index_borrow(b) = ()

implement buf_unindex_borrow(b) = let
    val+ @BUF(A, cap, len) = b
    prval () = fold@(b)
in
end

(* Growth to a proven capacity: the result type says need <= m, so the writes
   that follow are discharged by the type checker. The policy is buf_ensure's
   (at least double). *)
implement bufn_reserve(b, need) = let
    val cap = bufn_capacity(b)
in
    if need <= cap then
        ()
    else
        grow_buffer(b, cap, need)
end

(* ---- proven range copies (see mem.sats) ----
   Both ranges lie inside their allocations by type, so the bytes move with one memmove and no
   test; k = 0 moves nothing (the offsets are at most the capacity, inside the allocation). *)

fun bytes_move(dst: ptr, src: ptr, k: size_t): void = let
    (* memmove returns its destination, dst itself: nothing to check *)
    val _ = c_memmove(dst, src, k)
in
end

implement bufn_copy(dst, d_off, src, s_off, k) =
    bytes_move(
        ptr_add<byte>(bufn_ptr(dst), d_off),
        ptr_add<byte>(bufn_ptr(src), s_off),
        g1int2uint_int_size(k)
    )

implement bufn_move(b, d_off, s_off, k) = let
    val p = bufn_ptr(b)
in
    bytes_move(ptr_add<byte>(p, d_off), ptr_add<byte>(p, s_off), g1int2uint_int_size(k))
end

(* src stays where it is while dst grows: the two owners are different buffers. *)
implement buf_append_range(dst, src, s_off, k) =
    buf_append(dst, ptr_add<byte>(bufn_ptr(src), s_off), k)

(* ---- total range scans (see mem.sats) ---- *)

(* x clamped into [0, m]; the result never lies below x unless x is past m
   (clamp_lo), and never above x unless x is negative (clamp_hi). *)
fun clamp_lo{m:nat}{x:int}(
    m: int(m),
    x: int(x)
): [h:nat | h <= m; h >= x || (x > m && h == m)] int(h) =
    if x < 0 then 0 else if x < m then x else m

fun clamp_hi{m:nat}{x:int}(
    m: int(m),
    x: int(x)
): [h:nat | h <= m; h <= x || (x < 0 && h == 0)] int(h) =
    if x < 0 then 0 else if x < m then x else m

fun clamp_to{m:nat}(m: int(m), x: int): [h:nat | h <= m] int(h) = let
    val k = airlock_int(x)
in
    if k < 0 then 0 else if k < m then k else m
end

fun is_class(v: int, c1: int, c2: int): bool = if v = c1 then true else v = c2

(* What a range scan looks for, given by each scan as a local instance of this template: a
   byte of the class {c1, c2} (find) or a byte outside it (skip). The loops below are
   specialised per instance, so the choice costs nothing inside them. *)
extern fun{} scan$hit(v: int, c1: int, c2: int): bool

(* first i in [i, h) whose byte the scan looks for *)
fun{} scan_fwd{l:addr}{n:nat | n <= SZ_MAX}{i,h:nat | i <= h; h <= n} .<h-i>. (
    A: !arrayptr(byte, l, n + 1),
    i: int(i),
    h: int(h),
    c1: int,
    c2: int
): [r:int | r >= ~1; r < 0 || (i <= r && r < h)] int(r) =
    if i < h then let
        val v = byte2int0(arrayptr_get_at(A, g1int2uint_int_size(i)))
    in
        if scan$hit<>(v, c1, c2) then
            i
        else
            scan_fwd<> {l}{n}{i + 1,h}(A, i + 1, h, c1, c2)
    end else
        ~1

(* last i in [lo, i) whose byte matches *)
fun{} scan_bwd{l:addr}{n:nat | n <= SZ_MAX}{lo,i:nat | lo <= i; i <= n} .<i-lo>. (
    A: !arrayptr(byte, l, n + 1),
    lo: int(lo),
    i: int(i),
    c1: int,
    c2: int
): [r:int | r >= ~1; r < 0 || (lo <= r && r < i)] int(r) =
    if i > lo then let
        val j = i - 1
        val v = byte2int0(arrayptr_get_at(A, g1int2uint_int_size(j)))
    in
        if scan$hit<>(v, c1, c2) then
            j
        else
            scan_bwd<> {l}{n}{lo,i - 1}(A, lo, j, c1, c2)
    end else
        ~1

fun{} fwd_in{l:addr}{n:nat | n <= SZ_MAX}{m:nat | m <= n}{f,t:int}(
    A: !arrayptr(byte, l, n + 1),
    len: int(m),
    from: int(f),
    to: int(t),
    c1: int,
    c2: int
): [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r) = let
    val [lo:int] lo = clamp_lo(len, from)
    val [hi:int] hi = clamp_hi(len, to)
in
    if lo <= hi then let
        val [r:int] r = scan_fwd<> {l}{n}{lo,hi}(A, lo, hi, c1, c2)
    in
        if r < 0 then ~1 else r
    end else
        ~1
end

fun{} bwd_in{l:addr}{n:nat | n <= SZ_MAX}{m:nat | m <= n}{f,t:int}(
    A: !arrayptr(byte, l, n + 1),
    len: int(m),
    from: int(f),
    to: int(t),
    c1: int,
    c2: int
): [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r) = let
    val [lo:int] lo = clamp_lo(len, from)
    val [hi:int] hi = clamp_hi(len, to)
in
    if lo <= hi then let
        val [r:int] r = scan_bwd<> {l}{n}{lo,hi}(A, lo, hi, c1, c2)
    in
        if r < 0 then ~1 else r
    end else
        ~1
end

(* The scans of the class {c1, c2} (find) and of the bytes outside it (skip); cap states the
   static capacity n for the template calls. *)
fun find_fwd{l:addr}{n:nat | n <= SZ_MAX}{m:nat | m <= n}{f,t:int}(
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    len: int(m),
    from: int(f),
    to: int(t),
    c1: int,
    c2: int
): [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r) = let
    implement scan$hit<>(v, c1, c2) = is_class(v, c1, c2)
in
    fwd_in<> {l}{n}{m}{f,t}(A, len, from, to, c1, c2)
end

fun find_bwd{l:addr}{n:nat | n <= SZ_MAX}{m:nat | m <= n}{f,t:int}(
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    len: int(m),
    from: int(f),
    to: int(t),
    c1: int,
    c2: int
): [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r) = let
    implement scan$hit<>(v, c1, c2) = is_class(v, c1, c2)
in
    bwd_in<> {l}{n}{m}{f,t}(A, len, from, to, c1, c2)
end

fun skip_fwd{l:addr}{n:nat | n <= SZ_MAX}{m:nat | m <= n}{f,t:int}(
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    len: int(m),
    from: int(f),
    to: int(t),
    c1: int,
    c2: int
): [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r) = let
    implement scan$hit<>(v, c1, c2) = not(is_class(v, c1, c2))
in
    fwd_in<> {l}{n}{m}{f,t}(A, len, from, to, c1, c2)
end

fun skip_bwd{l:addr}{n:nat | n <= SZ_MAX}{m:nat | m <= n}{f,t:int}(
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    len: int(m),
    from: int(f),
    to: int(t),
    c1: int,
    c2: int
): [r:int | r >= ~1; r < 0 || (f <= r && r < t)] int(r) = let
    implement scan$hit<>(v, c1, c2) = not(is_class(v, c1, c2))
in
    bwd_in<> {l}{n}{m}{f,t}(A, len, from, to, c1, c2)
end

implement buf_find_byte(b, from, to, c) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = len
            val r = find_fwd(A, cap, k, from, to, c, c)
        in
            fold@(b);
            r
        end

implement buf_rfind_byte(b, from, to, c) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = len
            val r = find_bwd(A, cap, k, from, to, c, c)
        in
            fold@(b);
            r
        end

implement buf_find_either(b, from, to, c1, c2) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = len
            val r = find_fwd(A, cap, k, from, to, c1, c2)
        in
            fold@(b);
            r
        end

implement buf_skip_either(b, from, to, c1, c2) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = len
            val r = skip_fwd(A, cap, k, from, to, c1, c2)
        in
            fold@(b);
            r
        end

implement buf_rskip_either(b, from, to, c1, c2) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = len
            val r = skip_bwd(A, cap, k, from, to, c1, c2)
        in
            fold@(b);
            r
        end

fun peek_in{l:addr}{n:nat}{m:nat | m <= n}(
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    len: int(m),
    i: int
): [v:int | v >= ~1; v < 256] int(v) = let
    val k = airlock_int(i)
in
    if k >= 0 then (
        if k < len then
            byte_nat(arrayptr_get_at(A, g1int2uint_int_size(k)))
        else
            ~1
    ) else
        ~1
end

implement buf_peek(b, i) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = len
            val r = peek_in(A, cap, k, i)
        in
            fold@(b);
            r
        end

fun byte_is_in{l:addr}{n:nat}{m:nat | m <= n}(
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    len: int(m),
    i: int,
    c: int
): bool = let
    val k = airlock_int(i)
in
    if k >= 0 then (
        if k < len then
            byte2int0(arrayptr_get_at(A, g1int2uint_int_size(k))) = c
        else
            false
    ) else
        false
end

implement buf_byte_is(b, i, c) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = len
            val r = byte_is_in(A, cap, k, i, c)
        in
            fold@(b);
            r
        end

(* [off, off+n) fits inside m: the offset and count are static facts. *)
fun fit{m:nat}(
    m: int(m),
    off0: int,
    n0: int
): @(bool, [o,k:nat | o + k <= m] @(int(o), int(k))) = let
    val off = airlock_int(off0)
    val n = airlock_int(n0)
in
    if off >= 0 then (
        if off <= m then (
            if n >= 0 then (
                if n <= m - off then
                    @(true, @(off, n))
                else
                    @(false, @(0, 0))
            ) else
                @(false, @(0, 0))
        ) else
            @(false, @(0, 0))
    ) else
        @(false, @(0, 0))
end

(* ---- append a source range (see mem.sats buf_append_at) ---- *)

fun append_reject_reason(st: int, n: int): string =
    if st < 0 then
        "negative_start"
    else if n < 0 then
        "negative_count"
    else
        "past_capacity"

(* The range is not read: the destination keeps its bytes and its length. *)
fun append_rejected(st: int, n: int, cap: int): void =
    println!(
        "event=buf_append_at status=rejected reason=",
        append_reject_reason(st, n),
        " start=",
        st,
        " count=",
        n,
        " capacity=",
        cap,
        " fallback=nothing_copied"
    )

(* The range is parsed once against the source's capacity (fit: o + k <= cap), so the copy
   never leaves the allocation; an empty count is a no-op wherever it starts. *)
implement buf_append_at(dst, src, st, n) =
    if n = 0 then
        ()
    else
        case+ src of
        | @BUF(A, cap, len) => let
                val c = cap
                val @(ok, @(o, k)) = fit(c, st, n)
                val p = ptr_add<byte>(arrayptr2ptr(A), o)
                prval () = fold@(src)
            in
                if ok then
                    buf_append(dst, p, k)
                else
                    append_rejected(st, n, c)
            end

fun eq_loop
    {l1,l2:addr}
    {n1,n2:nat | n1 <= SZ_MAX; n2 <= SZ_MAX}
    {m1,m2:nat}
    {ao,bo,k:nat | ao + k <= m1; bo + k <= m2; m1 <= n1; m2 <= n2}
    .<k>.
(
    A1: !arrayptr(byte, l1, n1 + 1),
    A2: !arrayptr(byte, l2, n2 + 1),
    ao: int(ao),
    bo: int(bo),
    k: int(k)
): bool =
    if k > 0 then let
        val x = byte2int0(arrayptr_get_at(A1, g1int2uint_int_size(ao)))
        val y = byte2int0(arrayptr_get_at(A2, g1int2uint_int_size(bo)))
    in
        if x = y then
            eq_loop{l1,l2}{n1,n2}{m1,m2}(A1, A2, ao + 1, bo + 1, k - 1)
        else
            false
    end else
        true

fun range_eq_in{l1,l2:addr}{n1,n2:nat | n1 <= SZ_MAX; n2 <= SZ_MAX}{m1,m2:nat | m1 <= n1; m2 <= n2}(
    A1: !arrayptr(byte, l1, n1 + 1),
    cap1: int(n1),
    len1: int(m1),
    ao: int,
    A2: !arrayptr(byte, l2, n2 + 1),
    cap2: int(n2),
    len2: int(m2),
    bo: int,
    n: int
): bool = let
    val @(ok1, @(o1, k1)) = fit(len1, ao, n)
    val @(ok2, @(o2, k2)) = fit(len2, bo, n)
in
    if ok1 then (
        if ok2 then (
            if k1 = k2 then
                eq_loop{l1,l2}{n1,n2}{m1,m2}(A1, A2, o1, o2, k1)
            else
                false
        ) else
            false
    ) else
        false
end

implement buf_range_eq(a, ao, b, bo, n) =
    case+ a of
    | @BUF(A1, cap1, len1) => (
            case+ b of
            | @BUF(A2, cap2, len2) => let
                    val k1 = len1
                    val k2 = len2
                    val r = range_eq_in(A1, cap1, k1, ao, A2, cap2, k2, bo, n)
                in
                    fold@(b);
                    fold@(a);
                    r
                end
        )

(* x and y are the same byte up to ASCII case: equal, or one is the other case of the letter x
   (A..Z is 65..90, a..z is 97..122). Only the buffer byte x has a range, so the case offset is
   taken from it. *)
fun same_ascii_ci{x:nat | x < 256}(x: int(x), y: int): bool =
    if x = y then
        true
    else if x >= 65 then (
        if x <= 90 then
            y = x + ASCII_CASE_DELTA
        else if x >= 97 then (
            if x <= 122 then
                y = x - ASCII_CASE_DELTA
            else
                false
        ) else
            false
    ) else
        false

(* How a string compares with the buffer bytes, given by each comparison as a local instance of
   this template: exactly, or ASCII letters without case. The loop is specialised per instance,
   so the choice costs nothing inside it. *)
extern fun{} str$same{x:nat | x < 256}(x: int(x), y: int): bool

fun{} str_loop
    {l:addr}
    {n:nat | n <= SZ_MAX}
    {m:nat}
    {o,k:nat | o + k <= m; m <= n}
    {j:nat | j + k <= SZ_MAX}
    .<k>.
(A: !arrayptr(byte, l, n + 1), o: int(o), s: string, j: int(j), k: int(k)): bool =
    if k > 0 then let
        val x = byte_nat(arrayptr_get_at(A, g1int2uint_int_size(o)))
        val y = c_str_byte(s, j)
    in
        if str$same<>(x, y) then
            str_loop<> {l}{n}{m}(A, o + 1, s, j + 1, k - 1)
        else
            false
    end else
        true

fun{} has_str_in{l:addr}{n:nat | n <= SZ_MAX}{m:nat | m <= n}(
    A: !arrayptr(byte, l, n + 1),
    len: int(m),
    off: int,
    s: string
): bool = let
    val @(ok, @(o, k)) = fit(len, off, c_strlen(s))
in
    if ok then
        str_loop<> {l}{n}{m}(A, o, s, 0, k)
    else
        false
end

(* The exact and the ASCII-caseless comparison; cap states the static capacity n for the
   template calls. *)
fun has_str_exact{l:addr}{n:nat | n <= SZ_MAX}{m:nat | m <= n}(
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    len: int(m),
    off: int,
    s: string
): bool = let
    implement str$same<>(x, y) = x = y
in
    has_str_in<> {l}{n}{m}(A, len, off, s)
end

fun has_str_fold{l:addr}{n:nat | n <= SZ_MAX}{m:nat | m <= n}(
    A: !arrayptr(byte, l, n + 1),
    cap: int(n),
    len: int(m),
    off: int,
    s: string
): bool = let
    implement str$same<>(x, y) = same_ascii_ci(x, y)
in
    has_str_in<> {l}{n}{m}(A, len, off, s)
end

(* The public face still takes the case choice as a bool (its callers are not migrated yet);
   it picks one of the two comparisons here, once. *)
implement buf_has_str_at(b, off, s, ci) =
    case+ b of
    | @BUF(A, cap, len) => let
            val k = len
            val r = (
                if ci then
                    has_str_fold(A, cap, k, off, s)
                else
                    has_str_exact(A, cap, k, off, s)
            ): bool
        in
            fold@(b);
            r
        end

implement buf_terminate(b) =
    case+ b of
    | @BUF(A, cap, len) => let
            val () = arrayptr_set_at(A, g1int2uint_int_size(len), int2byte0(0))
        in
            fold@(b)
        end

fun push_str_loop{j,k:nat | j + k <= SZ_MAX} .<k>. (
    b: &Buf >> _,
    s: string,
    j: int(j),
    k: int(k)
): void =
    if k > 0 then let
        val () = buf_push(b, c_str_byte(s, j))
    in
        push_str_loop(b, s, j + 1, k - 1)
    end else
        ()

implement buf_push_cstr_range(b, s, from, to) = let
    val [sl:int] sl = airlock_int(c_strlen(s))
in
    if sl >= 0 then let
        val [lo:int] lo = clamp_to(sl, from)
        val [hi:int] hi = clamp_to(sl, to)
    in
        if lo < hi then let
            (* The bytes pushed end at hi: a range past SZ_MAX cannot be held. *)
            val () = size_admit(hi)
        in
            push_str_loop(b, s, lo, hi - lo)
        end else
            ()
    end else
        ()
end
