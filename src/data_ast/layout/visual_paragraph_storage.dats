#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "mem.sats"
#include "mem_array.hats"

(* Tail recursive: done covers the i slots already written, rest the n-i left. *)
fun initialize{l:addr}{i,n:nat | i <= n} .<n-i>. (
    done: array_v(VisualParagraphSlot, l, i), rest: array_v(
        VisualParagraphSlot?,
        l + i * sizeof(VisualParagraphSlot),
        n - i
    ) | p: ptr(l + i * sizeof(VisualParagraphSlot)),
    i: int(i),
    n: int(n)
): (array_v(VisualParagraphSlot, l, n) | void) =
    if i >= n then let
        prval () = array_v_unnil(rest)
    in
        (done | ())
    end else let
        prval (head, tail) = array_v_uncons(rest)
        val () = ptr_set<VisualParagraphSlot>(head | p, None_vt())
        prval done = array_v_extend(done, head)
    in
        initialize(done, tail | ptr_add<VisualParagraphSlot>(p, 1), i + 1, n)
    end

(* A negative slot count is rejected visibly: the table is made with no slots. *)
fun slot_count(count: int): [n:nat] int(n) = let
    val [c:int] c = airlock_int(count)
in
    if c >= 0 then
        c
    else let
        val () =
            println!("event=visual_paragraphs_make status=rejected reason=negative_count value=", c)
    in
        0
    end
end

implement visual_paragraphs_make(count) = let
    val n = slot_count(count)
    val (pf, gc | p) = mem_array_ptr_alloc<VisualParagraphSlot>(i2sz(n))
    val (ready | ()) = initialize(array_v_nil(), pf | p, 0, n)
in
    VisualParagraphs(ready, gc | p, n, 0LL)
end

implement visual_paragraph_dispose(paragraph) = let
    val+ ~VisualParagraph(analysis, base, length, bytes) = paragraph
in
    native_text_analysis_dispose(analysis)
end

fun release(slot: VisualParagraphSlot): void =
    case+ slot of
    | ~None_vt() => ()
    | ~Some_vt(paragraph) => visual_paragraph_dispose(paragraph)

fun dispose{l:addr}{i,n:nat | i <= n} .<n-i>. (
    done: array_v(VisualParagraphSlot?, l, i), rest: array_v(
        VisualParagraphSlot,
        l + i * sizeof(VisualParagraphSlot),
        n - i
    ) | p: ptr(l + i * sizeof(VisualParagraphSlot)),
    i: int(i),
    n: int(n)
): (array_v(VisualParagraphSlot?, l, n) | void) =
    if i >= n then let
        prval () = array_v_unnil(rest)
    in
        (done | ())
    end else let
        prval (head, tail) = array_v_uncons(rest)
        val slot = ptr_get<VisualParagraphSlot>(head | p)
        val () = release(slot)
        prval done = array_v_extend(done, head)
    in
        dispose(done, tail | ptr_add<VisualParagraphSlot>(p, 1), i + 1, n)
    end

implement visual_paragraphs_dispose(paragraphs) = let
    val+ ~VisualParagraphs(pf, gc | p, n, bytes) = paragraphs
    val (uninitialized | ()) = dispose(array_v_nil(), pf | p, 0, n)
in
    mem_array_ptr_free<VisualParagraphSlot>(uninitialized, gc | p, i2sz(n))
end

fun slot_bytes(slot: !VisualParagraphSlot): llint =
    case+ slot of
    | None_vt() => 0LL
    | Some_vt(paragraph) => let
            val+ VisualParagraph(a, b, n, bytes) = paragraph
        in
            bytes
        end

fun take_slot(slot: &VisualParagraphSlot >> _, bytes: &llint >> _): VisualParagraphSlot = let
    val old = slot
    val () = bytes := bytes - slot_bytes(old)
    val () = slot := None_vt()
in
    old
end

(* Slot `at` of n: the line index is parsed once against the static count n. *)
fun take_at{l:addr}{n:nat}(
    pf: array_v(VisualParagraphSlot, l, n) | p: ptr(l),
    n: int(n),
    line: int,
    bytes: &llint >> _
): (array_v(VisualParagraphSlot, l, n) | VisualParagraphSlot) = let
    val s = airlock_int(line)
in
    if s >= 0 then (
        if s < n then let
            val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(s))
            val r = take_slot(!cell, bytes)
        in
            (restore(at) | r)
        end else
            (pf | None_vt())
    ) else
        (pf | None_vt())
end

implement visual_paragraphs_take(paragraphs, line) = let
    val+ @VisualParagraphs(pf, gc | p, n, bytes) = paragraphs
    val (back | result) = take_at(pf | p, n, line, bytes)
    prval () = pf := back
    prval () = fold@(paragraphs)
in
    result
end

fun put_slot(
    slot: &VisualParagraphSlot >> _,
    paragraph: VisualParagraph,
    bytes: &llint >> _
): void = let
    val old = slot
    val () = bytes := bytes - slot_bytes(old)
    val () = release(old)
    val+ VisualParagraph(a, b, n, charge) = paragraph
    val () = bytes := bytes + charge
in
    slot := Some_vt(paragraph)
end

fun put_at{l:addr}{n:nat}(
    pf: array_v(VisualParagraphSlot, l, n) | p: ptr(l),
    n: int(n),
    line: int,
    paragraph: VisualParagraph,
    bytes: &llint >> _
): (array_v(VisualParagraphSlot, l, n) | void) = let
    val s = airlock_int(line)
in
    if s >= 0 then (
        if s < n then let
            val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(s))
            val () = put_slot(!cell, paragraph, bytes)
        in
            (restore(at) | ())
        end else let
            val () = visual_paragraph_dispose(paragraph)
        in
            (pf | ())
        end
    ) else let
        val () = visual_paragraph_dispose(paragraph)
    in
        (pf | ())
    end
end

implement visual_paragraphs_put(paragraphs, line, paragraph) = let
    val+ @VisualParagraphs(pf, gc | p, n, bytes) = paragraphs
    val (back | ()) = put_at(pf | p, n, line, paragraph, bytes)
    prval () = pf := back
    prval () = fold@(paragraphs)
in
    ()
end

implement visual_paragraph_take(plans, line) = let
    val+ VisualPlans(pf, gc | p, n, paragraphs, bytes) = plans
in
    visual_paragraphs_take(paragraphs, line)
end

implement visual_paragraph_put(plans, line, paragraph) = let
    val+ VisualPlans(pf, gc | p, n, paragraphs, bytes) = plans
in
    visual_paragraphs_put(paragraphs, line, paragraph)
end
