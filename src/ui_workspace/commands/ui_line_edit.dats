(* The one-line editor of the prompts, queries and paths: a key press on a text and its
   selection. Offsets are naturals within the text's length, so every sum is proven
   (arith_strict). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/utf8_encoding.hats"

staload "mem.sats"
staload "core_platform/input.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_menu.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* An offset of the selection within a text of n bytes: one beyond the text (the text changed
   under it) reads as the end. *)
fun line_pos_within{n:nat}(p: Nat, n: int(n)): [q:nat | q <= n] int(q) = if p <= n then p else n

implement line_selection_end(b) = let
    val n = buf_len(b)
in
    @{caret = n, mark = n}
end

implement edit_line_caret(b, sel) = line_pos_within(sel.caret, buf_len(b))

implement edit_line_mark(b, sel) = line_pos_within(sel.mark, buf_len(b))

(* The caret at c, nothing selected. *)
fun line_caret_at(c: Nat): LineSelection = @{caret = c, mark = c}

(* The selection's two ends in text order, each within a text of n bytes. *)
fun line_sel_range{n:nat}(
    sel: LineSelection,
    n: int(n)
): [lo,hi:nat | lo <= hi; hi <= n] @(int(lo), int(hi)) = let
    val c = line_pos_within(sel.caret, n)
    val m = line_pos_within(sel.mark, n)
in
    if c <= m then @(c, m) else @(m, c)
end

(* The start of the UTF-8 character that ends at n (at most n bytes back, so prev <= n). *)
fun buf_utf8_prev{n:nat}(b: !Buf, n: int(n)): [p:nat | p <= n] int(p) =
    if n <= 1 then
        0
    else let
        fun back{lim,k:nat | k <= n} .<lim>. (
            b: !Buf,
            k: int(k),
            lim: int(lim)
        ): [p:nat | p <= n] int(p) =
            if lim > 0 then (
                if k <= 0 then
                    0
                else let
                    val by = buf_peek(b, k - 1)
                in
                    if by < 128 orelse by >= 192 then
                        k - 1
                    else
                        back(b, k - 1, lim - 1)
                end
            ) else
                n - 1 (* four continuation bytes: malformed, drop one byte *)
    in
        back(b, n, 4)
    end

(* The end of the UTF-8 character that starts at c in a text of n bytes: its lead byte and at
   most three continuation bytes. *)
fun buf_utf8_next{n,c:nat | n <= SZ_MAX; c < n}(
    b: !Buf,
    n: int(n),
    c: int(c)
): [q:nat | c < q; q <= n] int(q) = let
    fun forward{lim,k:nat | c < k; k <= n} .<lim>. (
        b: !Buf,
        k: int(k),
        lim: int(lim)
    ): [q:nat | c < q; q <= n] int(q) =
        if lim <= 0 then
            k
        else if k >= n then
            k
        else let
            val by = buf_peek(b, k)
        in
            if by >= UTF8_CONTINUATION_BASE andalso by <= UTF8_CONTINUATION_LIMIT then
                forward(b, k + 1, lim - 1)
            else
                k
        end
in
    forward(b, c + 1, UTF8_MAX_SEQUENCE_BYTES - 1)
end

(* A byte a line keeps: printable ASCII and every byte of a UTF-8 sequence; control bytes and
   DEL are dropped. *)
fun line_byte_kept(by: int): bool = ige(by, CHAR_SPACE) andalso ine(by, CHAR_DEL)

fun is_line_break(by: int): bool = ieq(by, CHAR_LF) orelse ieq(by, CHAR_CR)

(* Bytes [lo, hi) of a text of n bytes are cut out: b keeps [0, lo), the result holds [hi, n)
   until line_join puts it back after whatever is pushed at lo. *)
fun line_split{n,lo,hi:nat | n <= SZ_MAX; lo <= hi; hi <= n}(
    b: &Buf >> Buf,
    n: int(n),
    lo: int(lo),
    hi: int(hi)
): Buf = let
    var tail = buf_make(n - hi + 1)
    val () = buffer_append_range(tail, b, hi, n)
    val () = buf_truncate(b, lo)
in
    tail
end

(* The held tail goes back after the text; the caret is where it starts. *)
fun line_join(b: &Buf >> Buf, sel: &LineSelection >> _, tail: Buf): void = let
    val c = buf_len(b)
    val () = buffer_append_all(b, tail)
    val () = buf_free(tail)
in
    sel := line_caret_at(c)
end

(* Bytes [lo, hi) are removed; the caret is where they were. *)
fun line_remove{n,lo,hi:nat | n <= SZ_MAX; lo <= hi; hi <= n}(
    b: &Buf >> Buf,
    sel: &LineSelection >> _,
    n: int(n),
    lo: int(lo),
    hi: int(hi)
): void = let
    val tail = line_split(b, n, lo, hi)
in
    line_join(b, sel, tail)
end

(* The selection ends where the caret is (Enter, Escape, Up, Down): the result passes through. *)
fun edit_collapse(b: !Buf, sel: &LineSelection >> _, result: EditResult): EditResult =
    (sel := line_caret_at(edit_line_caret(b, sel)); result)

(* Backspace: the selection, else the character before the caret; nothing at the start. *)
fun edit_backspace(b: &Buf >> Buf, sel: &LineSelection >> _): EditResult = let
    val n = buf_len(b)
    val @(lo, hi) = line_sel_range(sel, n)
in
    if lo < hi then
        (line_remove(b, sel, n, lo, hi); EditChanged)
    else if hi > 0 then let
        val prev = buf_utf8_prev(b, hi)
        val () = line_remove(b, sel, n, prev, hi)
    in
        EditChanged
    end else
        EditNone
end

(* Delete: the selection, else the character after the caret; nothing at the end. *)
fun edit_delete(b: &Buf >> Buf, sel: &LineSelection >> _): EditResult = let
    val n = buf_len(b)
    val @(lo, hi) = line_sel_range(sel, n)
in
    if lo < hi then
        (line_remove(b, sel, n, lo, hi); EditChanged)
    else if hi < n then let
        val next = buf_utf8_next(b, n, hi)
        val () = line_remove(b, sel, n, hi, next)
    in
        EditChanged
    end else
        EditNone
end

(* The first n bytes of the indexed scratch are the typed text (n <= capacity). *)
fun push_typed_run{m:nat}{n,j:nat | n <= m; n <= SZ_MAX; j <= n} .<n-j>. (
    b: &Buf >> Buf,
    scratch: !BufN(m),
    n: int(n),
    j: int(j)
): void =
    if j >= n then
        ()
    else let
        val by = bufn_get(scratch, j)
        val () = if line_byte_kept(by) then buf_push(b, by) else ()
    in
        push_typed_run(b, scratch, n, j + 1)
    end

(* Whether a byte of [j, n) is one a line keeps. *)
fun typed_has_kept{m:nat}{n,j:nat | n <= m; n <= SZ_MAX; j <= n} .<n-j>. (
    t: !BufN(m),
    n: int(n),
    j: int(j)
): bool =
    if j >= n then
        false
    else if line_byte_kept(bufn_get(t, j)) then
        true
    else
        typed_has_kept(t, n, j + 1)

(* The typed text goes in at the caret in place of the selection; a key that typed nothing
   keeps both. *)
fun edit_type{m:nat}(b: &Buf >> Buf, sel: &LineSelection >> _, text: !BufN(m)): EditResult = let
    val t = bufn_len(text)
in
    if typed_has_kept(text, t, 0) then let
        val n = buf_len(b)
        val @(lo, hi) = line_sel_range(sel, n)
        val tail = line_split(b, n, lo, hi)
        val () = push_typed_run(b, text, t, 0)
        val () = line_join(b, sel, tail)
    in
        EditChanged
    end else
        EditNone
end

fun edit_select_all(b: !Buf, sel: &LineSelection >> _): EditResult = let
    val n = buf_len(b)
    val () = sel := @{caret = n, mark = 0}
in
    EditNone
end

(* The selected text, put in clip; nothing without a selection. *)
fun edit_copy(b: !Buf, sel: LineSelection, clip: &Buf >> Buf): EditResult = let
    val @(lo, hi) = line_sel_range(sel, buf_len(b))
in
    if lo < hi then let
        val () = buffer_clear(clip)
        val () = buffer_append_range(clip, b, lo, hi)
    in
        EditCopied
    end else
        EditNone
end

fun edit_cut(b: &Buf >> Buf, sel: &LineSelection >> _, clip: &Buf >> Buf): EditResult =
    if is_edit_clip_filled(edit_copy(b, sel, clip)) then let
        val n = buf_len(b)
        val @(lo, hi) = line_sel_range(sel, n)
        val () = line_remove(b, sel, n, lo, hi)
    in
        EditCut
    end else
        EditNone

(* Ctrl with a letter: c is the letter (key_press_char). *)
fun edit_line_chord(
    b: &Buf >> Buf,
    sel: &LineSelection >> _,
    clip: &Buf >> Buf,
    c: int
): EditResult =
    if ieq(c, CHAR_LOWER_A) then
        edit_select_all(b, sel)
    else if ieq(c, CHAR_LOWER_C) then
        edit_copy(b, sel, clip)
    else if ieq(c, CHAR_LOWER_X) then
        edit_cut(b, sel, clip)
    else if ieq(c, CHAR_LOWER_V) then
        EditPaste
    else
        EditNone

(* Left without Shift: a selection ends at its start, else the caret steps one character back. *)
fun caret_left(b: !Buf, sel: LineSelection): Nat = let
    val @(lo, hi) = line_sel_range(sel, buf_len(b))
in
    if lo < hi then lo else buf_utf8_prev(b, lo)
end

(* Right without Shift: a selection ends at its end, else the caret steps one character on. *)
fun caret_right(b: !Buf, sel: LineSelection): Nat = let
    val n = buf_len(b)
    val @(lo, hi) = line_sel_range(sel, n)
in
    if lo < hi then
        hi
    else if hi < n then
        buf_utf8_next(b, n, hi)
    else
        n
end

(* Left / Right / Home / End without Shift: the caret moves, nothing stays selected. *)
fun edit_move_caret(b: !Buf, sel: &LineSelection >> _, k: !KeyPress): EditResult = let
    val c = (
        if key_press_is(k, KeyLeft) then
            caret_left(b, sel)
        else if key_press_is(k, KeyRight) then
            caret_right(b, sel)
        else if key_press_is(k, KeyHome) then
            0
        else
            buf_len(b)
    ): Nat
    val () = sel := line_caret_at(c)
in
    EditNone
end

(* The caret one character back with Shift: the mark stays. *)
fun extend_left(b: !Buf, sel: LineSelection): Nat = buf_utf8_prev(b, edit_line_caret(b, sel))

(* The caret one character on with Shift: the mark stays. *)
fun extend_right(b: !Buf, sel: LineSelection): Nat = let
    val n = buf_len(b)
    val c = line_pos_within(sel.caret, n)
in
    if c < n then buf_utf8_next(b, n, c) else n
end

(* Left / Right / Home / End with Shift: the caret moves, the mark stays (the selection grows or
   shrinks). *)
fun edit_extend_selection(b: !Buf, sel: &LineSelection >> _, k: !KeyPress): EditResult = let
    val c = (
        if key_press_is(k, KeyLeft) then
            extend_left(b, sel)
        else if key_press_is(k, KeyRight) then
            extend_right(b, sel)
        else if key_press_is(k, KeyHome) then
            0
        else
            buf_len(b)
    ): Nat
    val () = sel := @{caret = c, mark = edit_line_mark(b, sel)}
in
    EditNone
end

(* Keys that move the caret along the line. *)
fun key_moves_caret(k: !KeyPress): bool =
    key_press_is(k, KeyLeft)
        orelse key_press_is(k, KeyRight)
        orelse key_press_is(k, KeyHome)
        orelse key_press_is(k, KeyEnd)

(* A line has no line above or below: Up and Down only end the selection. *)
fun key_leaves_line(k: !KeyPress): bool = key_press_is(k, KeyUp) orelse key_press_is(k, KeyDown)

fun edit_caret_key(b: !Buf, sel: &LineSelection >> _, k: !KeyPress): EditResult =
    if key_press_shift(k) then
        edit_extend_selection(b, sel, k)
    else
        edit_move_caret(b, sel, k)

implement edit_line(b, sel, clip, k, text) =
    if key_press_ctrl(k) then
        edit_line_chord(b, sel, clip, key_press_char(k))
    else if key_press_is(k, KeyBackspace) then
        edit_backspace(b, sel)
    else if key_press_is(k, KeyDelete) then
        edit_delete(b, sel)
    else if key_press_is(k, KeyReturn) then
        edit_collapse(b, sel, EditSubmit)
    else if key_press_is(k, KeyEscape) then
        edit_collapse(b, sel, EditCancel)
    else if key_moves_caret(k) then
        edit_caret_key(b, sel, k)
    else if key_leaves_line(k) then
        edit_collapse(b, sel, EditNone)
    else
        edit_type(b, sel, text)

(* [s, e) of the pasted bytes without their leading and trailing line breaks. *)
fun paste_trim_end{m:nat}{s,e:nat | s <= e; e <= m; e <= SZ_MAX} .<e-s>. (
    p: !BufN(m),
    s: int(s),
    e: int(e)
): [r:nat | s <= r; r <= e] int(r) =
    if e <= s then
        e
    else if is_line_break(bufn_get(p, e - 1)) then
        paste_trim_end(p, s, e - 1)
    else
        e

fun paste_trim_start{m:nat}{s,e:nat | s <= e; e <= m; e <= SZ_MAX} .<e-s>. (
    p: !BufN(m),
    s: int(s),
    e: int(e)
): [r:nat | s <= r; r <= e] int(r) =
    if s >= e then
        s
    else if is_line_break(bufn_get(p, s)) then
        paste_trim_start(p, s + 1, e)
    else
        s

(* Whether a CR at j is followed by a LF before e. *)
fun crlf_at{m:nat}{j,e:nat | j < e; e <= m; e <= SZ_MAX}(p: !BufN(m), j: int(j), e: int(e)): bool =
    if j + 1 < e then
        ieq(bufn_get(p, j), CHAR_CR) andalso ieq(bufn_get(p, j + 1), CHAR_LF)
    else
        false

(* One pasted byte at j < e: a line break becomes a space (CR LF one space: the CR is
   dropped), a kept byte is copied, any other control byte is dropped. *)
fun push_pasted_byte{m:nat}{j,e:nat | j < e; e <= m; e <= SZ_MAX}(
    b: &Buf >> Buf,
    p: !BufN(m),
    j: int(j),
    e: int(e)
): void = let
    val by = bufn_get(p, j)
    val crlf = crlf_at(p, j, e)
in
    if crlf then
        ()
    else if is_line_break(by) then
        buf_push(b, CHAR_SPACE)
    else if line_byte_kept(by) then
        buf_push(b, by)
    else
        ()
end

fun push_pasted_run{m:nat}{j,e:nat | j <= e; e <= m; e <= SZ_MAX} .<e-j>. (
    b: &Buf >> Buf,
    p: !BufN(m),
    j: int(j),
    e: int(e)
): void =
    if j >= e then
        ()
    else let
        val () = push_pasted_byte(b, p, j, e)
    in
        push_pasted_run(b, p, j + 1, e)
    end

implement edit_line_paste(b, sel, pasted) = let
    val e = paste_trim_end(pasted, 0, bufn_len(pasted))
    val s = paste_trim_start(pasted, 0, e)
in
    if s < e then let
        val n = buf_len(b)
        val @(lo, hi) = line_sel_range(sel, n)
        val tail = line_split(b, n, lo, hi)
        val () = push_pasted_run(b, pasted, s, e)
        val () = line_join(b, sel, tail)
    in
        EditChanged
    end else
        EditNone
end
