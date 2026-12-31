#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "win/text_field.sats"

implement field_kind_code(kind) =
    case+ kind of
    | FieldNone() => 0
    | FieldNote() => 1
    | FieldLine() => 2

implement is_field(a, b) = field_kind_code(a) = field_kind_code(b)

implement text_field_none() =
    @{kind = FieldNone(), turn = 0, at = 0, anchor = 0, caret = 0, text = buf_make(64)}

implement text_field_free(field) = buf_free(field.text)

implement field_place_none() = @{at = 0, anchor = 0, caret = 0}

(* ---- What the keyboard has ---- *)

fun same_from{c,d,n,i:nat | n <= c; n <= d; i <= n; n <= SZ_MAX} .<n-i>. (
    a: !BufN(c),
    b: !BufN(d),
    n: int(n),
    i: int(i)
):<> bool =
    if i = n then
        true
    else if bufn_get(a, i) <> bufn_get(b, i) then
        false
    else
        same_from(a, b, n, i + 1)

fn same_text{c,d:nat}(a: !BufN(c), b: !BufN(d)):<> bool = let
    val n = bufn_len(a)
in
    if n = bufn_len(b) then
        same_from(a, b, n, 0)
    else
        false
end

fn holds_text{d:nat}(held: !Buf, text: !BufN(d)):<> bool = let
    val () = buf_index_borrow(held)
    val same = same_text(held, text)
    val () = buf_unindex_borrow(held)
in
    same
end

implement field_is_shown(field, kind, place, text) =
    if not(is_field(field.kind, kind)) then
        false
    else if field.at <> place.at then
        false
    else if field.anchor <> place.anchor then
        false
    else if field.caret <> place.caret then
        false
    else
        holds_text(field.text, text)

(* Showings are told from one another by their number, not counted: after the last comes the first. *)
#define TURN_LAST 1000000000

fn turn_after(turn: Nat):<> Nat = if turn < TURN_LAST then turn + 1 else 1

implement field_shown(field, kind, place, text) = let
    val () = buf_free(field.text)
    val () = field.text := text
    val () = field.kind := kind
    val () = field.turn := turn_after(field.turn)
    val () = field.at := place.at
    val () = field.anchor := place.anchor
in
    field.caret := place.caret
end

(* ---- An edit ---- *)

(* The place i is where a character of the n bytes starts, or their end. *)
fn is_boundary{c,n:nat | n <= c}(b: !BufN(c), n: int(n), i: Nat):<> bool =
    if i > n then
        false
    else if i = n then
        true
    else let
        val byte = bufn_get(b, i)
    in
        if byte < 128 then true else byte >= 192
    end

(* The window with the edit in it: before [0, start), then the text, then [finish, n). *)
fn edited_text
    {c,n,start,finish,m,k:nat |
        n <= c;
        c <= SZ_MAX;
        start <= finish;
        finish <= n;
        k <= m;
        k <= SZ_MAX
    }
(
    b: !BufN(c),
    n: int(n),
    start: int(start),
    finish: int(finish),
    text: !BufN(m),
    k: int(k)
):<1> Buf = let
    var out = buf_make(64)
    val () = buf_append_range(out, b, 0, start)
    val () = buf_append_range(out, text, 0, k)
    val () = buf_append_range(out, b, finish, n - finish)
in
    out
end

fn selects_in{c:nat}(text: !BufN(c), edit: FieldEdit):<> bool = let
    val n = bufn_len(text)
in
    if is_boundary(text, n, edit.anchor) then
        is_boundary(text, n, edit.caret)
    else
        false
end

fn selects_well(text: !Buf, edit: FieldEdit):<> bool = let
    val () = buf_index_borrow(text)
    val well = selects_in(text, edit)
    val () = buf_unindex_borrow(text)
in
    well
end

(* What came of the window, None when the edit names no part of it. *)
fn window_edited_in{c,n:nat | c <= SZ_MAX}(
    held: !BufN(c),
    edit: FieldEdit,
    text: !BufN(n)
):<1> Option_vt(Buf) = let
    val n = bufn_len(held)
    val start = edit.start
    val finish = edit.finish
in
    if start > finish then
        None_vt()
    else if finish > n then
        None_vt()
    else if not(is_boundary(held, n, start)) then
        None_vt()
    else if not(is_boundary(held, n, finish)) then
        None_vt()
    else
        Some_vt(edited_text(held, n, start, finish, text, bufn_len(text)))
end

fn window_edited{n:nat}(held: !Buf, edit: FieldEdit, text: !BufN(n)):<1> Option_vt(Buf) = let
    val () = buf_index_borrow(held)
    val made = window_edited_in(held, edit, text)
    val () = buf_unindex_borrow(held)
in
    made
end

implement field_edited(field, edit, text) =
    if edit.turn <> field.turn then
        EditStale()
    else
        case+ window_edited(field.text, edit, text) of
        | ~None_vt() => EditNonsense()
        | ~Some_vt(made) =>
            if selects_well(made, edit) then let
                val () = buf_free(field.text)
                val () = field.text := made
                val () = field.anchor := edit.anchor
                val () = field.caret := edit.caret
            in
                EditTaken()
            end else let
                val () = buf_free(made)
            in
                EditNonsense()
            end

(* ---- The window ---- *)

(* The keyboard is shown another window when the selection comes this near to an end of its own that is not an end of the
   text. *)
#define NEAR 256

fn window_anew{n:nat | n <= SZ_MAX}{lo,hi:nat | lo <= hi; hi <= n}(
    n: int(n),
    lo: int(lo),
    hi: int(hi)
):<> FieldWindow(n, lo, hi) =
    if lo > FIELD_REACH then (
        if n - hi > FIELD_REACH then
            @{start = lo - FIELD_REACH, finish = hi + FIELD_REACH}
        else
            @{start = lo - FIELD_REACH, finish = n}
    ) else if n - hi > FIELD_REACH then
        @{start = 0, finish = hi + FIELD_REACH}
    else
        @{start = 0, finish = n}

fn well_inside
    {n:nat | n <= SZ_MAX}
    {lo,hi:nat | lo <= hi; hi <= n}
    {a,e:nat | a <= lo; hi <= e; e <= n}
(n: int(n), lo: int(lo), hi: int(hi), start: int(a), finish: int(e)):<> bool =
    if start > 0 andalso lo - start < NEAR then
        false
    else if finish = n then
        true
    else
        finish - hi >= NEAR

implement field_window(n, lo, hi, at, len) =
    if len = 0 then
        window_anew(n, lo, hi)
    else if len > FIELD_ROOM then
        window_anew(n, lo, hi)
    else if at > lo then
        window_anew(n, lo, hi)
    else if len > n - at then
        window_anew(n, lo, hi)
    else if at + len < hi then
        window_anew(n, lo, hi)
    else if well_inside(n, lo, hi, at, at + len) then
        @{start = at, finish = at + len}
    else
        window_anew(n, lo, hi)
