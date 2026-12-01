#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
#include "foundation/checked_ix.hats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_line.sats"

typedef OrderLevels = @{
    minimum = int,
    maximum = int
}

(* The output column holds f entries, each a scalar position below f (f <= w); the scalars
   below the finish f are scanned and the kept ones are written from slot 0. *)
fun collect{w,f:nat | f <= w}{m,i,k:nat | k + m <= f; i + m <= f} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    output: !arrayptr(Ix(f), f),
    i: int(i),
    count: int(k)
): [t:int | k <= t; t <= k + m] int(t) =
    if m = 0 then
        count
    else if bidi_class_is_removed(bidi_original_at(work, i)) then
        collect(m - 1, work, output, i + 1, count)
    else let
        val () = arrayptr_set_at_gint<Ix(f)>(output, count, i)
    in
        collect(m - 1, work, output, i + 1, count + 1)
    end

(* The levels of the stored positions: each one is a position of the work already. *)
fun limits{w,f:nat | f <= w}{t,i:nat | t <= f; i <= t} .<t-i>. (
    t: int(t),
    work: !BidiWorkOf(w),
    output: !arrayptr(Ix(f), f),
    i: int(i),
    state: OrderLevels
): OrderLevels =
    if i >= t then
        state
    else let
        val level = bidi_level_at(work, arrayptr_get_at_gint<Ix(f)>(output, i))
        val minimum =
            if ieq(imod(level, 2), 1) then
                imin(state.minimum, level)
            else
                state.minimum
        val next = @{minimum = minimum, maximum = imax(state.maximum, level)}
    in
        limits(t, work, output, i + 1, next)
    end

fun reverse{f,n,l,r:nat | l + n <= f; r + 1 <= f; n <= r + 1} .<n>. (
    n: int(n),
    output: !arrayptr(Ix(f), f),
    left: int(l),
    right: int(r)
): void =
    if n = 0 then
        ()
    else let
        val old = arrayptr_get_at_gint<Ix(f)>(output, left)
        val () =
            arrayptr_set_at_gint<Ix(f)>(output, left, arrayptr_get_at_gint<Ix(f)>(output, right))
        val () = arrayptr_set_at_gint<Ix(f)>(output, right, old)
    in
        if right = 0 then
            ()
        else
            reverse(n - 1, output, left + 1, right - 1)
    end

fun span_end{w,f:nat | f <= w}{total,i:nat | total <= f; i <= total} .<total-i>. (
    work: !BidiWorkOf(w),
    output: !arrayptr(Ix(f), f),
    i: int(i),
    total: int(total),
    level: int
): [j:int | i <= j; j <= total] int(j) =
    if i >= total then
        i
    else if ilt(bidi_level_at(work, arrayptr_get_at_gint<Ix(f)>(output, i)), level) then
        i
    else
        span_end(work, output, i + 1, total, level)

fun reverse_group{w,f:nat | f <= w}{total,i:nat | total <= f; i < total}(
    work: !BidiWorkOf(w),
    output: !arrayptr(Ix(f), f),
    i: int(i),
    total: int(total),
    level: int
): [j:int | i < j; j <= total] int(j) = let
    val finish = span_end(work, output, i + 1, total, level)
    val () = reverse((finish - i) / 2, output, i, finish - 1)
in
    finish
end

fun reorder_level{w,f:nat | f <= w}{total,i:nat | total <= f; i <= total} .<total-i>. (
    work: !BidiWorkOf(w),
    output: !arrayptr(Ix(f), f),
    i: int(i),
    total: int(total),
    level: int
): void =
    if i >= total then
        ()
    else if ilt(bidi_level_at(work, arrayptr_get_at_gint<Ix(f)>(output, i)), level) then
        reorder_level(work, output, i + 1, total, level)
    else
        reorder_level(work, output, reverse_group(work, output, i, total, level), total, level)

fun reorder{w,f:nat | f <= w}{total,n:nat | total <= f} .<n>. (
    n: int(n),
    work: !BidiWorkOf(w),
    output: !arrayptr(Ix(f), f),
    total: int(total),
    level: int
): void =
    if n = 0 then
        ()
    else let
        val () = reorder_level(work, output, 0, total, level)
    in
        reorder(n - 1, work, output, total, isub(level, 1))
    end

fun order_of{w,f:nat | f <= w}(
    work: !BidiWorkOf(w),
    output: arrayptr(Ix(f), f),
    m: int(f)
): BidiOrder = let
    val total = collect(m, work, output, 0, 0)
    val range = limits(total, work, output, 0, @{minimum = 127, maximum = 0})
    val steps = airlock_int(iadd(isub(range.maximum, range.minimum), 1))
    (* A negative step count is the empty level range: no level to reverse. *)
    val () =
        if steps >= 0 then
            reorder(steps, work, output, total, range.maximum)
        else
            ()
in
    BidiOrder(output, m, total, 0)
end

implement bidi_line_order(work, finish) = order_of(work, mem_array_make_range(finish), finish)

implement bidi_line_whole(work, base) = let
    val n = bidi_count(work)
    val () = bidi_line_reset(work, n, base)
in
    bidi_line_order(work, n)
end

fun stored{f,i:nat | i < f}(output: !arrayptr(Ix(f), f), i: int(i)): int =
    arrayptr_get_at_gint<Ix(f)>(output, i)

implement bidi_order_count(order) = let
    val+ BidiOrder(output, size, total, offset) = order
in
    total
end

implement bidi_order_at{t}{i}(order, i) = let
    val+ BidiOrder(output, size, total, offset) = order
in
    checked_nat("bidi_order_at", iadd(offset, stored(output, i)))
end

implement bidi_order_opt{t}(order, i) = let
    val+ BidiOrder(output, size, total, offset) = order
    val k = airlock_int(i)
in
    if k < 0 then
        @(false, 0)
    else if k >= total then
        @(false, 0)
    else
        @(true, iadd(offset, stored(output, k)))
end

(* The stored positions stay line-local; the offset makes them document indices. *)
implement bidi_order_shift(order, start) = let
    val+ @BidiOrder(output, size, total, offset) = order
    val () = offset := iadd(offset, start)
in
    fold@(order)
end

implement bidi_order_dispose(order) = let
    val+ ~BidiOrder(output, size, total, offset) = order
in
    mem_array_free(output, i2sz(size))
end
