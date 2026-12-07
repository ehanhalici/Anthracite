#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/text/span/font_span_types.sats"
staload "mem.sats"
#include "mem_array.hats"
#include "data_ast/layout/layout_gate.hats"

(* Tail recursive: done covers the i slots already written, rest the n-i left. *)
fun initialize{l:addr}{i,n:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    done: array_v(VisualPlanSlot, l, i), rest: array_v(
        VisualPlanSlot?,
        l + i * sizeof(VisualPlanSlot),
        n - i
    ) | p: ptr(l + i * sizeof(VisualPlanSlot)),
    i: int(i),
    n: int(n)
): (array_v(VisualPlanSlot, l, n) | void) =
    if i >= n then let
        prval () = array_v_unnil(rest)
    in
        (done | ())
    end else let
        prval (head, tail) = array_v_uncons(rest)
        val () = ptr_set<VisualPlanSlot>(head | p, VisualPlanEmpty())
        prval done = array_v_extend(done, head)
    in
        initialize(done, tail | ptr_add<VisualPlanSlot>(p, 1), i + 1, n)
    end

(* The cache holds at most VISUAL_ROW_PLAN_CACHE_ENTRIES slots; a negative count is
   rejected visibly: the table is made with no slots. *)
fun slot_count(count: int): [n:nat | n <= VISUAL_ROW_PLAN_SLOTS] int(n) = let
    val c = index_below(VISUAL_ROW_PLAN_CACHE_ENTRIES, count)
in
    if c >= 0 then
        c
    else if ilt(count, 0) then let
        val () =
            println!("event=visual_plans_make status=rejected reason=negative_count value=", count)
    in
        0
    end else
        VISUAL_ROW_PLAN_CACHE_ENTRIES
end

implement visual_plans_make(count, lines) = let
    val n = slot_count(count)
    val (pf, gc | p) = mem_array_ptr_alloc<VisualPlanSlot>(i2sz(n))
    val (ready | ()) = initialize(array_v_nil(), pf | p, 0, n)
in
    VisualPlans(ready, gc | p, n, visual_paragraphs_make(lines), 0LL)
end

fun release(slot: VisualPlanSlot): void =
    case+ slot of
    | ~VisualPlanEmpty() => ()
    | ~VisualPlanOwned(row, layout, bytes) => font_span_dispose(layout)

fun dispose{l:addr}{i,n:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    done: array_v(VisualPlanSlot?, l, i), rest: array_v(
        VisualPlanSlot,
        l + i * sizeof(VisualPlanSlot),
        n - i
    ) | p: ptr(l + i * sizeof(VisualPlanSlot)),
    i: int(i),
    n: int(n)
): (array_v(VisualPlanSlot?, l, n) | void) =
    if i >= n then let
        prval () = array_v_unnil(rest)
    in
        (done | ())
    end else let
        prval (head, tail) = array_v_uncons(rest)
        val slot = ptr_get<VisualPlanSlot>(head | p)
        val () = release(slot)
        prval done = array_v_extend(done, head)
    in
        dispose(done, tail | ptr_add<VisualPlanSlot>(p, 1), i + 1, n)
    end

implement visual_plans_dispose(plans) = let
    val+ ~VisualPlans(pf, gc | p, n, paragraphs, bytes) = plans
    val () = visual_paragraphs_dispose(paragraphs)
    val (uninitialized | ()) = dispose(array_v_nil(), pf | p, 0, n)
in
    mem_array_ptr_free<VisualPlanSlot>(uninitialized, gc | p, i2sz(n))
end

fun slot_memory(slot: !VisualPlanSlot): llint =
    case+ slot of
    | VisualPlanEmpty() => 0LL
    | VisualPlanOwned(row, layout, bytes) => bytes

fun take_slot(
    slot: &VisualPlanSlot >> _,
    row: int,
    bytes: &llint >> _
): Option_vt(FontSpanLayout) = let
    val () = bytes := bytes - slot_memory(slot)
    val old = slot
    val () = slot := VisualPlanEmpty()
in
    case+ old of
    | ~VisualPlanEmpty() => None_vt()
    | ~VisualPlanOwned(saved, layout, bytes) =>
        if ieq(saved, row) then
            Some_vt(layout)
        else let
            val () = font_span_dispose(layout)
        in
            None_vt()
        end
end

(* The cache is direct mapped: row r lives in slot r mod n (r >= 0, n > 0). *)
fun slot_of{r:nat}{n:pos}(row: int(r), n: int(n)): [k:nat | k < n] int(k) = let
    val (_ | k) = g1int_nmod2(row, n)
in
    k
end

fun take_at{l:addr}{n:nat}(
    pf: array_v(VisualPlanSlot, l, n) | p: ptr(l),
    n: int(n),
    row: int,
    bytes: &llint >> _
): (array_v(VisualPlanSlot, l, n) | Option_vt(FontSpanLayout)) = let
    val r = index_below(VISUAL_ROW_INDEX_BOUND, row)
in
    if r >= 0 then (
        if n > 0 then let
            val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(slot_of(r, n)))
            val l = take_slot(!cell, row, bytes)
        in
            (restore(at) | l)
        end else
            (pf | None_vt())
    ) else
        (pf | None_vt())
end

implement visual_plans_take(plans, row) = let
    val+ @VisualPlans(pf, gc | p, n, paragraphs, bytes) = plans
    val (back | layout) = take_at(pf | p, n, row, bytes)
    prval () = pf := back
    prval () = fold@(plans)
in
    layout
end

fun put_slot(
    slot: &VisualPlanSlot >> _,
    row: int,
    layout: FontSpanLayout,
    bytes: &llint >> _
): void = let
    val charge = font_span_memory_bytes(layout)
    val () = bytes := bytes - slot_memory(slot) + charge
    val old = slot
    val () = release(old)
in
    slot := VisualPlanOwned(row, layout, charge)
end

fun put_at{l:addr}{n:nat}(
    pf: array_v(VisualPlanSlot, l, n) | p: ptr(l),
    n: int(n),
    row: int,
    layout: FontSpanLayout,
    bytes: &llint >> _
): (array_v(VisualPlanSlot, l, n) | void) = let
    val r = index_below(VISUAL_ROW_INDEX_BOUND, row)
in
    if r >= 0 then (
        if n > 0 then let
            val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(slot_of(r, n)))
            val () = put_slot(!cell, row, layout, bytes)
        in
            (restore(at) | ())
        end else let
            val () = font_span_dispose(layout)
        in
            (pf | ())
        end
    ) else let
        val () = font_span_dispose(layout)
    in
        (pf | ())
    end
end

implement visual_plans_put(plans, row, layout) = let
    val+ @VisualPlans(pf, gc | p, n, paragraphs, bytes) = plans
    val over = bytes + font_span_memory_bytes(layout) > VISUAL_ROW_PLAN_BUDGET_BYTES
in
    if over then let
        val () = font_span_dispose(layout)
        prval () = fold@(plans)
    in
        ()
    end else let
        val (back | ()) = put_at(pf | p, n, row, layout, bytes)
        prval () = pf := back
        prval () = fold@(plans)
    in
        ()
    end
end

implement visual_plans_bytes(plans) = let
    val+ VisualPlans(pf, gc | p, n, paragraphs, bytes) = plans
    val+ VisualParagraphs(ppf, pgc | ptr, count, paragraph_bytes) = paragraphs
in
    bytes
        + paragraph_bytes
        + g0int2int_int_llint(n) * g0int2int_int_llint(g0uint2int_size_int(sizeof<VisualPlanSlot>))
        + g0int2int_int_llint(count)
            * g0int2int_int_llint(g0uint2int_size_int(sizeof<VisualParagraphSlot>))
        + 128LL
end

fun forget_slot(slot: &VisualPlanSlot >> _, row: int, bytes: &llint >> _): void = let
    val stale = (
        case+ slot of
        | VisualPlanEmpty() => false
        | VisualPlanOwned(saved, layout, charge) => ige(saved, row)
    ): bool
in
    if stale then let
        val () = bytes := bytes - slot_memory(slot)
        val old = slot
        val () = slot := VisualPlanEmpty()
    in
        release(old)
    end else
        ()
end

fun forget{l:addr}{i,n:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    done: array_v(VisualPlanSlot, l, i), rest: array_v(
        VisualPlanSlot,
        l + i * sizeof(VisualPlanSlot),
        n - i
    ) | p: ptr(l + i * sizeof(VisualPlanSlot)),
    i: int(i),
    n: int(n),
    row: int,
    bytes: &llint >> _
): (array_v(VisualPlanSlot, l, n) | void) =
    if i >= n then let
        prval () = array_v_unnil(rest)
    in
        (done | ())
    end else let
        prval (head, tail) = array_v_uncons(rest)
        val () = forget_slot(!p, row, bytes)
        prval done = array_v_extend(done, head)
    in
        forget(done, tail | ptr_add<VisualPlanSlot>(p, 1), i + 1, n, row, bytes)
    end

implement visual_plans_detach(plans) = let
    val+ ~VisualPlans(pf, gc | p, n, paragraphs, bytes) = plans
    val+ ~VisualPlans(fresh_pf, fresh_gc | q, m, none, empty) = visual_plans_make(n, 0)
    val () = plans := VisualPlans(fresh_pf, fresh_gc | q, m, paragraphs, empty)
in
    VisualPlans(pf, gc | p, n, none, bytes)
end

(* Row indices after a splice point shift, so their cached plans would name other rows. *)
implement visual_plans_forget_from(plans, row) = let
    val+ @VisualPlans(pf, gc | p, n, paragraphs, bytes) = plans
    val (all | ()) = forget(array_v_nil(), pf | p, 0, n, row, bytes)
    prval () = pf := all
    prval () = fold@(plans)
in
    ()
end

(* The slot holds the plan of this very row. *)
fun slot_holds(slot: !VisualPlanSlot, row: int): bool =
    case+ slot of
    | VisualPlanEmpty() => false
    | VisualPlanOwned(saved, layout, charge) => ieq(saved, row)

(* The row index of the plan a slot holds, parsed once against the row bound: ~1 for an empty
   slot (and for a stored row outside the bound, which no slot is written with). *)
fun slot_index(slot: !VisualPlanSlot): [r:int | ~1 <= r; r < VISUAL_ROW_INDEX_BOUND_S] int(r) =
    case+ slot of
    | VisualPlanEmpty() => NO_INDEX
    | VisualPlanOwned(saved, layout, charge) => index_below(VISUAL_ROW_INDEX_BOUND, saved)

implement visual_plan_slot_release(slot) = release(slot)

fun lend_slot(slot: &VisualPlanSlot >> _, row: int, bytes: &llint >> _): VisualPlanSlot = let
    val () = bytes := bytes - slot_memory(slot)
    val old = slot
    val () = slot := VisualPlanEmpty()
in
    if slot_holds(old, row) then
        old
    else let
        val () = release(old)
    in
        VisualPlanEmpty()
    end
end

fun lend_at{l:addr}{n:nat}(
    pf: array_v(VisualPlanSlot, l, n) | p: ptr(l),
    n: int(n),
    row: int,
    bytes: &llint >> _
): (array_v(VisualPlanSlot, l, n) | VisualPlanSlot) = let
    val r = index_below(VISUAL_ROW_INDEX_BOUND, row)
in
    if r >= 0 then (
        if n > 0 then let
            val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(slot_of(r, n)))
            val lent = lend_slot(!cell, row, bytes)
        in
            (restore(at) | lent)
        end else
            (pf | VisualPlanEmpty())
    ) else
        (pf | VisualPlanEmpty())
end

implement visual_plans_lend(plans, row) = let
    val+ @VisualPlans(pf, gc | p, n, paragraphs, bytes) = plans
    val (back | lent) = lend_at(pf | p, n, row, bytes)
    prval () = pf := back
    prval () = fold@(plans)
in
    lent
end

(* The layout may have grown while it was lent (paint caches), so its charge is read again. *)
fun recharge(slot: !VisualPlanSlot): llint =
    case+ slot of
    | VisualPlanEmpty() => 0LL
    | @VisualPlanOwned(saved, layout, charge) => let
            val c = font_span_memory_bytes(layout)
            val () = charge := c
            prval () = fold@(slot)
        in
            c
        end

fun return_slot(
    slot: &VisualPlanSlot >> _,
    back: VisualPlanSlot,
    charge: llint,
    bytes: &llint >> _
): void = let
    val () = bytes := bytes - slot_memory(slot) + charge
    val old = slot
    val () = release(old)
in
    slot := back
end

fun return_at{l:addr}{n:nat}(
    pf: array_v(VisualPlanSlot, l, n) | p: ptr(l),
    n: int(n),
    back: VisualPlanSlot,
    charge: llint,
    bytes: &llint >> _
): (array_v(VisualPlanSlot, l, n) | void) = let
    val r = slot_index(back)
in
    if r >= 0 then (
        if n > 0 then let
            val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(slot_of(r, n)))
            val () = return_slot(!cell, back, charge, bytes)
        in
            (restore(at) | ())
        end else let
            val () = release(back)
        in
            (pf | ())
        end
    ) else let
        val () = release(back)
    in
        (pf | ())
    end
end

implement visual_plans_return(plans, slot) = let
    val charge = recharge(slot)
    val+ @VisualPlans(pf, gc | p, n, paragraphs, bytes) = plans
    val over = bytes + charge > VISUAL_ROW_PLAN_BUDGET_BYTES
in
    if over then let
        val () = release(slot)
        prval () = fold@(plans)
    in
        ()
    end else let
        val (back | ()) = return_at(pf | p, n, slot, charge, bytes)
        prval () = pf := back
        prval () = fold@(plans)
    in
        ()
    end
end
