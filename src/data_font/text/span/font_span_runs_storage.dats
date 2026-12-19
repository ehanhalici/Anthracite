#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"

(* Tail recursive: done covers the i slots already written, rest the n-i left. *)
fun initialize{l:addr}{i,n:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    done: array_v(FontSpanSlot, l, i), rest: array_v(
        FontSpanSlot?,
        l + i * sizeof(FontSpanSlot),
        n - i
    ) | p: ptr(l + i * sizeof(FontSpanSlot)),
    i: int(i),
    n: int(n)
):<!wrt>(array_v(FontSpanSlot, l, n) | void) =
    if i >= n then let
        prval () = array_v_unnil(rest)
    in
        (done | ())
    end else let
        prval (head, tail) = array_v_uncons(rest)
        val () = ptr_set<FontSpanSlot>(head | p, None_vt())
        prval done = array_v_extend(done, head)
    in
        initialize(done, tail | ptr_add<FontSpanSlot>(p, 1), i + 1, n)
    end

implement font_span_runs_make(n) = let
    val (pf, gc | p) = mem_array_ptr_alloc<FontSpanSlot>(i2sz(n))
    val (initialized | ()) = initialize(array_v_nil(), pf | p, 0, n)
in
    FontSpanRuns(initialized, gc | p, n)
end

fn released(slot: FontSpanSlot):<1> void =
    case+ slot of
    | ~None_vt() => ()
    | ~Some_vt(run) => font_native_run_dispose(run)

fun dispose{l:addr}{i,n:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    done: array_v(FontSpanSlot?, l, i), rest: array_v(
        FontSpanSlot,
        l + i * sizeof(FontSpanSlot),
        n - i
    ) | p: ptr(l + i * sizeof(FontSpanSlot)),
    i: int(i),
    n: int(n)
):<1>(array_v(FontSpanSlot?, l, n) | void) =
    if i >= n then let
        prval () = array_v_unnil(rest)
    in
        (done | ())
    end else let
        prval (head, tail) = array_v_uncons(rest)
        val slot = ptr_get<FontSpanSlot>(head | p)
        val () = released(slot)
        prval done = array_v_extend(done, head)
    in
        dispose(done, tail | ptr_add<FontSpanSlot>(p, 1), i + 1, n)
    end

implement font_span_runs_dispose(runs) = let
    val+ ~FontSpanRuns(pf, gc | p, n) = runs
    val (uninitialized | ()) = dispose(array_v_nil(), pf | p, 0, n)
in
    mem_array_ptr_free<FontSpanSlot>(uninitialized, gc | p, i2sz(n))
end
