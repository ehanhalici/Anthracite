(* The one-line editor of the prompts, queries and paths: a key press on a text and its
   selection. Offsets are naturals within the text's length, so every sum is proven
   (arith_strict). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/utf8_encoding.hats"

staload "mem.sats"
staload "win/input.sats"
staload "win/text_field.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/caret/caret_step.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "ui_workspace/commands/ui_menu.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* An offset of the selection within a text of n bytes: one beyond the text (the text changed
   under it) reads as the end. *)
fn line_pos_within{n:nat}(p: Nat, n: int(n)):<> [q:nat | q <= n] int(q) = if p <= n then p else n

implement line_selection_end(b) = let
    val n = buf_len(b)
in
    @{caret = n, mark = n}
end

implement edit_line_caret(b, sel) = line_pos_within(sel.caret, buf_len(b))

implement edit_line_mark(b, sel) = line_pos_within(sel.mark, buf_len(b))

(* The caret at c, nothing selected. *)
fn line_caret_at(c: Nat):<> LineSelection = @{caret = c, mark = c}

(* The selection within a text of n bytes. *)
fn line_sel_range{n:nat}(sel: LineSelection, n: int(n)):<1> TextSpan(n) =
    text_span(line_pos_within(sel.caret, n), line_pos_within(sel.mark, n))

(* How the caret rules read a line. *)
fn line_byte{n:nat}{p:nat | p < n}(b: !Buf, p: int(p)):<> [v:int | ~1 <= v; v < 256] int(v) =
    buf_peek(b, p)

fn line_back{n:nat}{p:nat | p <= n}(
    b: !Buf,
    p: int(p)
):<1> [r:nat | r <= p; r == 0 || r < p] int(r) = utf8_back(b, p)

fn line_next{n:nat}{p:nat | p <= n}(
    b: !Buf,
    n: int(n),
    p: int(p)
):<1> [r:nat | p <= r; r <= n; p == n || p < r] int(r) =
    if p < n then let
        val step = utf8_advance(b, n, p)
    in
        step.next
    end else
        p

fn line_reader{n:nat}(n: int(n)):<> TextReader(Buf, n) =
    @{length = n, byte = line_byte{n}, back = line_back{n}, next = line_next{n}}

(* A byte a line keeps: printable ASCII and every byte of a UTF-8 sequence; control bytes and
   DEL are dropped. *)
fn line_byte_kept(by: natLt(256)):<1> bool = by >= CHAR_SPACE andalso by != CHAR_DEL

fn is_line_break(by: natLt(256)):<1> bool = by = CHAR_LF orelse by = CHAR_CR

(* Bytes [lo, hi) of a text of n bytes are cut out: b keeps [0, lo), the result holds [hi, n)
   until line_join puts it back after whatever is pushed at lo. *)
fn line_split{n,lo,hi:nat | n <= SZ_MAX; lo <= hi; hi <= n}(
    b: &Buf >> Buf,
    n: int(n),
    lo: int(lo),
    hi: int(hi)
):<1> Buf = let
    var tail = buf_make(n - hi + 1)
    val () = buffer_append_rest(tail, b, hi)
    val () = buf_truncate(b, lo)
in
    tail
end

(* The held tail goes back after the text; the caret is where it starts. *)
fn line_join(b: &Buf >> Buf, sel: &LineSelection >> _, tail: Buf):<1> void = let
    val c = buf_len(b)
    val () = buffer_append_all(b, tail)
    val () = buf_free(tail)
in
    sel := line_caret_at(c)
end

(* Bytes [lo, hi) are removed; the caret is where they were. *)
fn line_remove{n,lo,hi:nat | n <= SZ_MAX; lo <= hi; hi <= n}(
    b: &Buf >> Buf,
    sel: &LineSelection >> _,
    n: int(n),
    lo: int(lo),
    hi: int(hi)
):<1> void = let
    val tail = line_split(b, n, lo, hi)
in
    line_join(b, sel, tail)
end

(* The selection ends where the caret is (Enter, Escape, Up, Down): the result passes through. *)
fn edit_collapse(b: !Buf, sel: &LineSelection >> _, result: EditResult):<!wrt> EditResult =
    (sel := line_caret_at(edit_line_caret(b, sel)); result)

(* A delete key: the selection, else the bytes the step passes; nothing at the end it goes to. *)
fn edit_cut_step(b: &Buf >> Buf, sel: &LineSelection >> _, step: CaretStep):<1> EditResult = let
    val n = buf_len(b)
    val read = line_reader(n)
    val caret = line_pos_within(sel.caret, n)
    val mark = line_pos_within(sel.mark, n)
    val cut = caret_cut(b, read, step, caret, mark)
in
    if cut.start < cut.finish then (
        line_remove(b, sel, n, cut.start, cut.finish);
        EditChanged
    ) else
        EditNone
end

(* The caret moves; the mark comes along or stays (the selection grows or shrinks). *)
fn edit_caret_step(
    b: !Buf,
    sel: &LineSelection >> _,
    arrows: LineArrows,
    motion: CaretMotion
):<1> EditResult = let
    val n = buf_len(b)
    val read = line_reader(n)
    val caret = line_pos_within(sel.caret, n)
    val mark = line_pos_within(sel.mark, n)
    val step =
        case+ arrows of
        | ArrowsByText() => motion.step
        | ArrowsOnScreen() => step_on_screen(b, read, motion.step, caret)
    val shown: CaretMotion = @{step = step, reach = motion.reach}
    val target = caret_target(b, read, shown, caret, mark)
    val other = (
        case+ motion.reach of
        | CaretMoves() => target
        | CaretSelects() => mark
    ): Nat
    val () = sel := @{caret = target, mark = other}
in
    EditNone
end

(* The first n bytes of the indexed scratch are the typed text (n <= capacity). *)
fun push_typed_run{m:nat}{n,j:nat | n <= m; n <= SZ_MAX; j <= n} .<n-j>. (
    b: &Buf >> Buf,
    scratch: !BufN(m),
    n: int(n),
    j: int(j)
):<1> void =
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
):<1> bool =
    if j >= n then
        false
    else if line_byte_kept(bufn_get(t, j)) then
        true
    else
        typed_has_kept(t, n, j + 1)

(* The typed text goes in at the caret in place of the selection; a key that typed nothing
   keeps both. *)
fn edit_type{m:nat}(b: &Buf >> Buf, sel: &LineSelection >> _, text: !BufN(m)):<1> EditResult = let
    val t = bufn_len(text)
in
    if typed_has_kept(text, t, 0) then let
        val n = buf_len(b)
        val span = line_sel_range(sel, n)
        val tail = line_split(b, n, span.start, span.finish)
        val () = push_typed_run(b, text, t, 0)
        val () = line_join(b, sel, tail)
    in
        EditChanged
    end else
        EditNone
end

fn edit_select_all(b: !Buf, sel: &LineSelection >> _):<!wrt> EditResult = let
    val n = buf_len(b)
    val () = sel := @{caret = n, mark = 0}
in
    EditNone
end

(* The selected text, put in clip; nothing without a selection. *)
fn edit_copy(b: !Buf, sel: LineSelection, clip: &Buf >> Buf):<1> EditResult = let
    val span = line_sel_range(sel, buf_len(b))
in
    if span.start < span.finish then let
        val () = buffer_clear(clip)
    in
        case+ buffer_append_sized(clip, b, span.start, span.finish - span.start) of
        | RangeCopied() => EditCopied
        | RangeOutside() => EditNone
    end else
        EditNone
end

fn edit_cut(b: &Buf >> Buf, sel: &LineSelection >> _, clip: &Buf >> Buf):<1> EditResult =
    if is_edit_clip_filled(edit_copy(b, sel, clip)) then let
        val n = buf_len(b)
        val span = line_sel_range(sel, n)
        val () = line_remove(b, sel, n, span.start, span.finish)
    in
        EditCut
    end else
        EditNone

(* The motion of a key on a line: the ones it shares with the note, and the line's start and end,
   which are those of the text. *)
fn line_motion(cmd: Cmd):<1> Option_vt(CaretMotion) =
    if is_cmd(cmd, CMD_CARET_LINE_START) then
        Some_vt(move_by(StepTextStart))
    else if is_cmd(cmd, CMD_CARET_LINE_END) then
        Some_vt(move_by(StepTextEnd))
    else if is_cmd(cmd, CMD_SELECT_LINE_START) then
        Some_vt(select_by(StepTextStart))
    else if is_cmd(cmd, CMD_SELECT_LINE_END) then
        Some_vt(select_by(StepTextEnd))
    else
        cmd_caret_motion(cmd)

(* The clipboard and selection commands; anything else is what the key typed. A chord with Ctrl
   types nothing. *)
fn edit_line_cmd{n:nat}(
    b: &Buf >> Buf,
    sel: &LineSelection >> _,
    clip: &Buf >> Buf,
    cmd: Cmd,
    k: !KeyPress,
    text: !BufN(n)
):<1> EditResult =
    if is_cmd(cmd, CMD_SELECT_ALL) then
        edit_select_all(b, sel)
    else if is_cmd(cmd, CMD_COPY) then
        edit_copy(b, sel, clip)
    else if is_cmd(cmd, CMD_CUT) then
        edit_cut(b, sel, clip)
    else if is_cmd(cmd, CMD_PASTE) then
        EditPaste
    else if key_press_ctrl(k) then
        EditNone
    else
        edit_type(b, sel, text)

(* The keys of the note's keymap: a delete key, a motion, else a command or typed text. *)
fn edit_line_key{n:nat}(
    b: &Buf >> Buf,
    sel: &LineSelection >> _,
    clip: &Buf >> Buf,
    cmd: Cmd,
    arrows: LineArrows,
    k: !KeyPress,
    text: !BufN(n)
):<1> EditResult =
    case+ cmd_caret_cut(cmd) of
    | ~Some_vt(step) => edit_cut_step(b, sel, step)
    | ~None_vt() =>
        case+ line_motion(cmd) of
        | ~Some_vt(motion) => edit_caret_step(b, sel, arrows, motion)
        | ~None_vt() => edit_line_cmd(b, sel, clip, cmd, k, text)

(* A line has no line above or below: Up and Down only end the selection. *)
fn key_leaves_line(k: !KeyPress):<1> bool = key_press_is(k, KeyUp) orelse key_press_is(k, KeyDown)

implement edit_line(b, sel, clip, km, arrows, k, text) = let
    val bare = not(key_press_ctrl(k))
in
    if bare andalso key_press_is(k, KeyReturn) then
        edit_collapse(b, sel, EditSubmit)
    else if bare andalso key_press_is(k, KeyEscape) then
        edit_collapse(b, sel, EditCancel)
    else if bare andalso key_leaves_line(k) then
        edit_collapse(b, sel, EditNone)
    else
        edit_line_key(b, sel, clip, keymap_key_cmd(km, k), arrows, k, text)
end

(* [s, e) of the pasted bytes without their leading and trailing line breaks. *)
fun paste_trim_end{m:nat}{s,e:nat | s <= e; e <= m; e <= SZ_MAX} .<e-s>. (
    p: !BufN(m),
    s: int(s),
    e: int(e)
):<1> [r:nat | s <= r; r <= e] int(r) =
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
):<1> [r:nat | s <= r; r <= e] int(r) =
    if s >= e then
        s
    else if is_line_break(bufn_get(p, s)) then
        paste_trim_start(p, s + 1, e)
    else
        s

(* Whether a CR at j is followed by a LF before e. *)
fn crlf_at{m:nat}{j,e:nat | j < e; e <= m; e <= SZ_MAX}(
    p: !BufN(m),
    j: int(j),
    e: int(e)
):<1> bool =
    if j + 1 < e then
        bufn_get(p, j) = CHAR_CR andalso bufn_get(p, j + 1) = CHAR_LF
    else
        false

(* One pasted byte at j < e: a line break becomes a space (CR LF one space: the CR is
   dropped), a kept byte is copied, any other control byte is dropped. *)
fn push_pasted_byte{m:nat}{j,e:nat | j < e; e <= m; e <= SZ_MAX}(
    b: &Buf >> Buf,
    p: !BufN(m),
    j: int(j),
    e: int(e)
):<1> void = let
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
):<1> void =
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
        val span = line_sel_range(sel, n)
        val tail = line_split(b, n, span.start, span.finish)
        val () = push_pasted_run(b, pasted, s, e)
        val () = line_join(b, sel, tail)
    in
        EditChanged
    end else
        EditNone
end

fn push_line_text(b: &Buf >> Buf, text: !Buf):<1> void = let
    val () = buf_index_borrow(text)
    val () = push_pasted_run(b, text, 0, bufn_len(text))
in
    buf_unindex_borrow(text)
end

implement edit_line_field(b, sel, edit, text) = let
    val n = buf_len(b)
    val span = text_span(line_pos_within(edit.start, n), line_pos_within(edit.finish, n))
    val changes = buf_len(text) > 0 orelse span.start < span.finish
    val () = (
        if changes then let
            val tail = line_split(b, n, span.start, span.finish)
            val () = push_line_text(b, text)
        in
            line_join(b, sel, tail)
        end else
            ()
    ): void
    val () = sel := @{caret = edit.caret, mark = edit.anchor}
in
    if changes then EditChanged else EditNone
end
