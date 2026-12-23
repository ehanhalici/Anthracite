#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
staload "ui_workspace/tabs/ui_tab.sats"

(* BUG-054: a fold belongs to the line it starts at. It stays when that start is edited, moves when
   the line is pushed down, and goes when the line is deleted or joined to the one before it. *)

#include "folds/fold_checks.hats"

(* The fold is on the marked line and is the only one; the line need not be a heading now. *)
fun held_wrong{n,t:nat}(d: !DocOf(n, t), name: string, mark: string): Bit = let
    val p = place_of(d, mark, 0)
    val has = (if p >= 0 then fold_has(d, p) else false): bool
    val folds = fold_count(d)
    val ok = has andalso folds = 1
    val () = println!(
        "event=fold_edit case=",
        name,
        " line=",
        p,
        " folded=",
        has,
        " folds=",
        folds,
        " ok=",
        ok
    )
in
    if ok then 0 else 1
end

fun text_wrong{n,t:nat}(d: !DocOf(n, t), name: string, want: string, caret: DocPos): Bit = let
    val long = (
        case+ strlen_of(want) of
        | ~StrlenFits(n) => n
        | ~StrlenTooLong() => 0
    ): Sz
    val same = place_of(d, want, 0) = 0 andalso doc_text_len(d) = long
    val ok = same andalso doc_caret(d) = caret andalso doc_anchor(d) = caret
    val () = println!(
        "event=fold_edit case=",
        name,
        " text=",
        same,
        " caret=",
        doc_caret(d),
        " anchor=",
        doc_anchor(d),
        " ok=",
        ok
    )
in
    if ok then 0 else 1
end

(* The line prefix command on the line of the caret, as the menu runs it. *)
fun with_prefix{p:nat | p <= LINE_PREFIX_MAX}(d: Doc, at: DocPos, pre: string(p)): Doc = let
    val () = doc_set_caret_move(d, at)
    val ts = tabs_set_line_prefix(TCons(d, buf_make(0), buf_make(0), 0LL, TNil()), 0, pre)
in
    case+ ts of
    | ~TCons(back, path, title, _, rest) => let
            val () = buf_free(path)
            val () = buf_free(title)
            val () = pending_work_publish(tabs_free(rest))
        in
            back
        end
    | ~TNil() => let
            val () = println!("event=fold_edit status=failed reason=tab_missing")
        in
            doc_open()
        end
end

(* The command is two undo steps, a cut and an insertion. *)
fun level_change{p:nat | p <= LINE_PREFIX_MAX}(
    pre: string(p),
    mark: string,
    changed: string,
    undone: string,
    redone: string
): natLte(3) = let
    val d0 = open_folded()
    val at = at_line(d0, TARGET)
    var d = with_prefix(d0, at, pre)
    val e1 = folded_wrong(d, changed, mark, 0)
    val () = (doc_undo(d); doc_undo(d))
    val e2 = target_wrong(d, undone)
    val () = (doc_redo(d); doc_redo(d))
    val e3 = folded_wrong(d, redone, mark, 0)
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2 + e3
end

(* The prefix taken away (the format cleared) and given back. *)
fun prefix_cleared(): natLte(2) = let
    val d0 = open_folded()
    val at = at_line(d0, TARGET)
    val d1 = with_prefix(d0, at, "")
    val e1 = held_wrong(d1, "prefix_cleared", "Hedef\n")
    var d = with_prefix(d1, at, "## ")
    val e2 = target_wrong(d, "prefix_given_back")
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2
end

fun typed_at_start(): natLte(3) = let
    var d = open_folded()
    val at = at_line(d, TARGET)
    val () = put_at(d, at, "#")
    val e1 = folded_wrong(d, "typed_at_start", "### Hedef\n", 0)
    val () = doc_undo(d)
    val e2 = target_wrong(d, "typed_at_start_undo")
    val () = doc_redo(d)
    val e3 = folded_wrong(d, "typed_at_start_redo", "### Hedef\n", 0)
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2 + e3
end

(* Two lines pasted, the second without its end: the heading's bytes go on that line. *)
fun pasted_at_start(): natLte(2) = let
    var d = open_folded()
    val at = at_line(d, TARGET)
    val () = put_at(d, at, "bir\niki ")
    val e1 = held_wrong(d, "pasted_at_start", "iki ## Hedef\n")
    val () = doc_undo(d)
    val e2 = target_wrong(d, "pasted_at_start_undo")
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2
end

fun cut_at_start(): natLte(3) = let
    var d = open_folded()
    val at = at_line(d, TARGET)
    val stop = min(doc_text_len(d), at + 1)
    val () = doc_delete_range(d, at, stop)
    val e1 = folded_wrong(d, "cut_at_start", "# Hedef\n", 0)
    val () = doc_undo(d)
    val e2 = target_wrong(d, "cut_at_start_undo")
    val () = doc_redo(d)
    val e3 = folded_wrong(d, "cut_at_start_redo", "# Hedef\n", 0)
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2 + e3
end

(* From the line marked `from` plus `skip` bytes to the line marked `to` plus `past` bytes. *)
fun cut_drops(
    text: string,
    name: string,
    from: string,
    skip: natLte(16),
    to: string,
    past: natLte(16)
): Bit = let
    var d = open_with(text, TARGET, 0)
    val len = doc_text_len(d)
    val a = min(len, at_line(d, from) + skip)
    val b = min(len, at_line(d, to) + past)
    val () = doc_delete_range(d, a, b)
    val e = folds_left_wrong(d, name, 0)
    val () = pending_work_publish(doc_free(d))
in
    e
end

fun lines_cut(): natLte(6) = let
    val whole = cut_drops(SOURCE, "line_cut", TARGET, 0, "hedef govde", 0)
    val title = cut_drops(SOURCE, "title_cut", TARGET, 0, TARGET, 8)
    val joined = cut_drops(SOURCE, "joined_to_text", "ust govde", 9, TARGET, 0)
    val headings = cut_drops(TWO_HEADINGS, "joined_to_heading", "# Ust", 5, TARGET, 0)
    val inside = cut_drops(SOURCE, "cut_into_heading", "ust govde", 4, TARGET, 3)
    val inside_two = cut_drops(TWO_HEADINGS, "cut_into_second", "# Ust", 3, TARGET, 1)
in
    (whole + title + joined) + (headings + inside + inside_two)
end

fun backspace_joins(): Bit = let
    var d = open_with(TWO_HEADINGS, TARGET, 0)
    val at = at_line(d, TARGET)
    val () = doc_set_caret_move(d, at)
    val () = doc_backspace(d)
    val e = folds_left_wrong(d, "backspace_joins", 0)
    val () = pending_work_publish(doc_free(d))
in
    e
end

(* The first heading's lines cut: both folds would now start at the same byte. *)
fun folds_meet(): natLte(2) = let
    var d = open_with(TWO_HEADINGS, TARGET, 0)
    val () = fold_line(d, "# Ust", 0)
    val second = at_line(d, TARGET)
    val () = doc_delete_range(d, 0, second)
    val e1 = target_wrong(d, "folds_meet")
    val () = fold_line(d, "# Son", 0)
    val a = at_line(d, TARGET)
    val b = at_line(d, "# Son")
    val () = doc_delete_range(d, a, b)
    val e2 = folded_wrong(d, "folds_meet_again", "# Son", 0)
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2
end

(* The lines from `from` up to "# Son" wrapped: the text, the caret, one undo step, and the fold on
   the line marked `held`. *)
fun wrap_over(
    name: string,
    from: string,
    pre: string,
    plen: natLte(8),
    suf: string,
    suflen: natLte(8),
    held: string,
    want: string,
    want_caret: DocPos
): natLte(6) = let
    var d = open_folded()
    val a = at_line(d, from)
    val b = at_line(d, "# Son")
    val () = select(d, a, b)
    val () = doc_wrap(d, pre, plen, suf, suflen)
    val e1 = text_wrong(d, name, want, want_caret)
    val e2 = held_wrong(d, name, held)
    val () = doc_undo(d)
    val e3 = text_wrong(d, name, SOURCE, b)
    val e4 = target_wrong(d, name)
    val () = doc_redo(d)
    val e5 = text_wrong(d, name, want, want_caret)
    val e6 = held_wrong(d, name, held)
    val () = pending_work_publish(doc_free(d))
in
    (e1 + e2 + e3) + (e4 + e5 + e6)
end

fun wraps(): natLte(18) = let
    val bold = wrap_over(
        "wrap_bold",
        TARGET,
        "**",
        2,
        "**",
        2,
        "**## Hedef\n",
        "# Ust\nust govde\n**## Hedef\nhedef govde\n**# Son\nson govde\n",
        41
    )
    val above = wrap_over(
        "wrap_from_above",
        "ust govde",
        "==",
        2,
        "==",
        2,
        TARGET,
        "# Ust\n==ust govde\n## Hedef\nhedef govde\n==# Son\nson govde\n",
        41
    )
    val block = wrap_over(
        "wrap_code_block",
        TARGET,
        "```\n",
        4,
        "\n```",
        4,
        TARGET,
        "# Ust\nust govde\n```\n## Hedef\nhedef govde\n\n```# Son\nson govde\n",
        45
    )
in
    bold + above + block
end

implement main0() = let
    val before = mem_live()
    val up = level_change("### ", "### Hedef\n", "level_up", "level_up_undo", "level_up_redo")
    val down = level_change("# ", "# Hedef\n", "level_down", "level_down_undo", "level_down_redo")
    val starts = prefix_cleared() + typed_at_start() + pasted_at_start() + cut_at_start()
    val gone = lines_cut() + backspace_joins() + folds_meet()
    val wrapped = wraps()
    val leak = (if ieq(before, mem_live()) then 0 else 1): Bit
    val errors = ((up + down) + starts) + (gone + (wrapped + leak))
    val () = println!("event=fold_anchor_contracts errors=", errors)
in
    if igt(errors, 0) then exit(1) else ()
end
