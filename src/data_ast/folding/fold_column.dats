#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
#include "mem_array.hats"
staload "data_ast/folding/fold_column.sats"

macdef FOLDS_ROOM_INITIAL = 16

implement fold_column_free{t}(folds) =
    case+ folds of
    | ~FoldsNone() => ()
    | ~FoldsHeld(rows, gc | p, room, _) =>
        mem_array_ptr_free<TextPlace(t)>(rows, gc | p, i2sz(room))

implement fold_column_count(folds) =
    case+ folds of
    | FoldsNone() => 0
    | FoldsHeld(_, _ | _, _, n) => n

implement fold_column_at{t,n}{i}(folds, i) =
    case+ folds of
    | @FoldsHeld(rows, _ | p, _, _) => let
            val place = array_get_at_gint<TextPlace(t)>(!p, i)
        in
            fold@(folds);
            place
        end

(* The index of the first place in [i, n) equal to the wanted one, or ~1. *)
fun find_from{t:nat}{l:addr}{n,c,i:nat | i <= n; n <= c; c <= SZ_MAX} .<n-i>. (
    rows: !array_v(TextPlace(t), l, c) | p: ptr(l),
    n: int(n),
    i: int(i),
    place: Sz
):<!ntm> [r:int | r >= ~1; r < n] int(r) =
    if i >= n then
        ~1
    else if array_get_at_gint<TextPlace(t)>(!p, i) = place then
        i
    else
        find_from{t}(rows | p, n, i + 1, place)

implement fold_column_has{t}(folds, place) =
    case+ folds of
    | FoldsNone() => false
    | @FoldsHeld(rows, _ | p, _, n) => let
            val r = find_from{t}(rows | p, n, 0, place)
        in
            fold@(folds);
            r >= 0
        end

(* An array of c places, all 0. *)
fun places_make{t:nat}{c:nat | c <= SZ_MAX}(
    room: int(c)
):<1> [l:addr] (array_v(TextPlace(t), l, c), mfree_gc_v(l) | ptr(l)) = let
    val (rows, gc | p) = mem_array_ptr_alloc<TextPlace(t)>(i2sz(room))
    val () = array_initize_elt<TextPlace(t)>(!p, i2sz(room), 0)
in
    (rows, gc | p)
end

(* The places [i, n) of one array into the same places of another. *)
fun places_copy
    {t,u:nat | t <= u}
    {l1,l2:addr}
    {c,m,n,i:nat | i <= n; n <= c; n <= m; m <= SZ_MAX}
    .<n-i>.
(
    from: !array_v(TextPlace(t), l1, c), into: !array_v(TextPlace(u), l2, m) | p: ptr(l1),
    q: ptr(l2),
    n: int(n),
    i: int(i)
):<!ntm,!wrt> void =
    if i < n then let
        val () = array_set_at_gint<TextPlace(u)>(!q, i, array_get_at_gint<TextPlace(t)>(!p, i))
    in
        places_copy{t,u}(from, into | p, q, n, i + 1)
    end else
        ()

implement fold_column_copy{t,u}(folds) =
    case+ folds of
    | FoldsNone() => FoldsNone()
    | @FoldsHeld(rows, _ | p, _, n) =>
        if n > 0 then let
            val kept = n
            val (into, gc | q) = places_make{u}(kept)
            val () = places_copy{t,u}(rows, into | p, q, kept, 0)
        in
            fold@(folds);
            FoldsHeld(into, gc | q, kept, kept)
        end else
            (fold@(folds); FoldsNone())

(* Room for one more place: a full array doubles. *)
fun folds_wider{t:nat}{l:addr}{c:nat | c <= SZ_MAX}(
    rows: array_v(TextPlace(t), l, c), gc: mfree_gc_v(l) | p: ptr(l),
    room: int(c)
):<1> [m:nat | c < m; m <= SZ_MAX][l2:addr] (
    array_v(TextPlace(t), l2, m), mfree_gc_v(l2) | ptr(l2),
    int(m)
) = let
    val wider = max(FOLDS_ROOM_INITIAL, room + room)
    val () = mem_array_admit(i2sz(wider))
    val (into, gc2 | q) = places_make{t}(wider)
    val () = places_copy{t,t}(rows, into | p, q, room, 0)
    val () = mem_array_ptr_free<TextPlace(t)>(rows, gc | p, i2sz(room))
in
    (into, gc2 | q, wider)
end

implement fold_column_push{t}(folds, place) =
    case+ folds of
    | ~FoldsNone() => let
            val (rows, gc | p) = places_make{t}(FOLDS_ROOM_INITIAL)
            val () = array_set_at_gint<TextPlace(t)>(!p, 0, place)
        in
            folds := FoldsHeld(rows, gc | p, FOLDS_ROOM_INITIAL, 1)
        end
    | @FoldsHeld(rows, gc | p, room, n) =>
        if n < room then let
            val () = array_set_at_gint<TextPlace(t)>(!p, n, place)
            val () = n := n + 1
        in
            fold@(folds)
        end else let
            val k = n
            val (into, gc2 | q, wider) = folds_wider{t}(rows, gc | p, room)
            val () = array_set_at_gint<TextPlace(t)>(!q, k, place)
            val () = free@{t}{0,0}(folds)
        in
            folds := FoldsHeld(into, gc2 | q, wider, k + 1)
        end

(* The places [i, n) other than the dropped one, put from w on in their order; the result is how many
   stay. *)
fun places_without{t:nat}{l:addr}{c,n,i,w:nat | w <= i; i <= n; n <= c; c <= SZ_MAX} .<n-i>. (
    rows: !array_v(TextPlace(t), l, c) | p: ptr(l),
    n: int(n),
    i: int(i),
    w: int(w),
    dropped: Sz
):<!ntm,!wrt> [r:nat | r <= n] int(r) =
    if i >= n then
        w
    else let
        val place = array_get_at_gint<TextPlace(t)>(!p, i)
    in
        if place = dropped then
            places_without{t}(rows | p, n, i + 1, w, dropped)
        else let
            val () = array_set_at_gint<TextPlace(t)>(!p, w, place)
        in
            places_without{t}(rows | p, n, i + 1, w + 1, dropped)
        end
    end

implement fold_column_drop{t}(folds, place) =
    case+ folds of
    | FoldsNone() => ()
    | @FoldsHeld(rows, _ | p, _, n) => let
            val () = n := places_without{t}(rows | p, n, 0, 0, place)
        in
            fold@(folds)
        end

fn touched_next(place: Nat, at: Sz, stop: Sz, so_far: FoldTouched):<> FoldTouched =
    if place = at then (
        case+ so_far of
        | NoFoldTouched() => FoldAtStart()
        | FoldAtStart() => FoldAtStart()
        | FoldAtFinish() => FoldAtFinish()
    ) else if place = stop then
        FoldAtFinish()
    else
        so_far

fun touched_from{t:nat}{l:addr}{n,c,i:nat | i <= n; n <= c; c <= SZ_MAX} .<n-i>. (
    rows: !array_v(TextPlace(t), l, c) | p: ptr(l),
    n: int(n),
    i: int(i),
    at: Sz,
    stop: Sz,
    so_far: FoldTouched
):<!ntm> FoldTouched =
    if i >= n then
        so_far
    else let
        val place = array_get_at_gint<TextPlace(t)>(!p, i)
    in
        touched_from{t}(rows | p, n, i + 1, at, stop, touched_next(place, at, stop, so_far))
    end

implement fold_column_touched{t}{a,x}(folds, at, del) =
    case+ folds of
    | FoldsNone() => NoFoldTouched()
    | @FoldsHeld(rows, _ | p, _, n) => let
            val touched = touched_from{t}(rows | p, n, 0, at, at + del, NoFoldTouched())
        in
            fold@(folds);
            touched
        end

(* Where a place of the text of t bytes is after the edit. *)
fn place_after{t:nat | t <= SZ_MAX}{a,x,y:nat | a + x <= t; y <= SZ_MAX}(
    place: TextPlace(t),
    at: int(a),
    del: int(x),
    ins: int(y)
):<> TextPlace(t - x + y) =
    if place < at then
        place
    else if place > at + del then
        place - del + ins
    else
        at

(* Tail recursive: done covers the i places already moved, rest the n - i left. *)
fun places_edit
    {t:nat | t <= SZ_MAX}
    {a,x,y:nat | a + x <= t; y <= SZ_MAX}
    {l:addr}
    {i,n:nat | i <= n; n <= SZ_MAX}
    .<n-i>.
(
    done: array_v(TextPlace(t - x + y), l, i), rest: array_v(
        TextPlace(t),
        l + i * sizeof(TextPlace(t)),
        n - i
    ) | p: ptr(l + i * sizeof(TextPlace(t))),
    i: int(i),
    n: int(n),
    at: int(a),
    del: int(x),
    ins: int(y)
):<!ntm,!wrt>(array_v(TextPlace(t - x + y), l, n) | void) =
    if i >= n then let
        prval () = array_v_unnil(rest)
    in
        (done | ())
    end else let
        prval (head, tail) = array_v_uncons(rest)
        val place = ptr_get<TextPlace(t)>(head | p)
        val () = ptr_set<TextPlace(t-x+y)>(head | p, place_after{t}{a,x,y}(place, at, del, ins))
        prval done = array_v_extend(done, head)
        val next = ptr_add<TextPlace(t)>(p, 1)
    in
        places_edit{t}{a,x,y}{l}{i + 1,n}(done, tail | next, i + 1, n, at, del, ins)
    end

implement fold_column_edit{t}{a,x,y}(folds, at, del, ins) =
    case+ folds of
    | ~FoldsNone() => folds := FoldsNone()
    | @FoldsHeld(rows, _ | p, room, _) => let
            val (moved | ()) = places_edit{t}{a,x,y}(array_v_nil(), rows | p, 0, room, at, del, ins)
            prval () = rows := moved
        in
            fold@(folds)
        end
