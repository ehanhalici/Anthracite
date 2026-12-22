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

(* BUG-051: a fold stays on its heading after an edit. The place a fold must have is always looked
   up in the text the edit left (the byte where the heading's line starts), never taken from the
   fold table. *)

typedef Bit = [b:nat | b <= 1] int(b)

typedef Place = [p:int | ~1 <= p; p <= SZ_MAX] int(p)

#define SOURCE "# Ust\nust govde\n## Hedef\nhedef govde\n# Son\nson govde\n"

#define TARGET "## Hedef\n"

fn line_opens(b: !Buf, p: Sz): bool = p = 0 orelse buf_byte_is(b, p - 1, CHAR_LF)

(* The start of the line that begins with mark, skipping the first `skip` such lines; ~1: none. *)
fun place_from{n,i:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    b: !Buf,
    n: int(n),
    i: int(i),
    mark: string,
    skip: Nat
): Place =
    if i >= n then
        ~1
    else if line_opens(b, i) andalso buf_has_str_at(b, i, mark) then (
        if skip = 0 then
            i
        else
            place_from(b, n, i + 1, mark, skip - 1)
    ) else
        place_from(b, n, i + 1, mark, skip)

fun place_in(b: !Buf, mark: string, skip: Nat): Place = let
    val n = buf_len(b)
in
    place_from(b, n, 0, mark, skip)
end

fun place_of{n,t:nat}(d: !DocOf(n, t), mark: string, skip: Nat): Place = let
    var b = buf_make(64)
    val () = doc_text(d, b)
    val r = place_in(b, mark, skip)
    val () = buf_free(b)
in
    r
end

(* The place of a line the test itself wrote. *)
fun at_line{n,t:nat}(d: !DocOf(n, t), mark: string): DocPos = let
    val p = place_of(d, mark, 0)
in
    if p >= 0 then
        p
    else let
        val () = println!("event=fold_edit status=failed reason=line_missing line=", mark)
    in
        exit(1)
    end
end

fun put(d: &Doc >> Doc, s: string): void =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => doc_insert(d, c_str_ptr(s), n)
    | ~StrlenTooLong() => ()

fun put_at(d: &Doc >> Doc, at: DocPos, s: string): void = let
    val () = doc_set_caret_move(d, at)
in
    put(d, s)
end

fun select{n,t:nat}(d: !DocOf(n, t), a: DocPos, b: DocPos): void = let
    val () = doc_set_caret_move(d, a)
in
    doc_set_caret_extend(d, b)
end

fun fold_line{n,t:nat}(d: !DocOf(n, t), mark: string, skip: Nat): void = let
    val p = place_of(d, mark, skip)
in
    if p >= 0 then fold_add(d, p) else ()
end

fun open_with(text: string, mark: string, skip: Nat): Doc = let
    var d: Doc = doc_open()
    val () = put(d, text)
    val () = fold_line(d, mark, skip)
    val () = doc_compute_foldability(d)
in
    d
end

fun open_folded(): Doc = open_with(SOURCE, TARGET, 0)

(* The folded line is the marked one, it is the only fold, and the line below it is hidden. *)
fun folded_wrong{n,t:nat}(d: !DocOf(n, t), name: string, mark: string, skip: Nat): Bit = let
    val p = place_of(d, mark, skip)
in
    if p < 0 then let
        val () = println!("event=fold_edit case=", name, " status=failed reason=heading_missing")
    in
        1
    end else let
        val has = fold_has(d, p)
        val folds = fold_count(d)
        val hidden = doc_is_line_hidden(d, doc_line_of(d, p) + 1)
        val ok = has andalso folds = 1 andalso hidden = 1
        val () = println!(
            "event=fold_edit case=",
            name,
            " heading=",
            p,
            " folded=",
            has,
            " folds=",
            folds,
            " body_hidden=",
            hidden,
            " ok=",
            ok
        )
    in
        if ok then 0 else 1
    end
end

fun target_wrong{n,t:nat}(d: !DocOf(n, t), name: string): Bit = folded_wrong(d, name, TARGET, 0)

fun folds_left_wrong{n,t:nat}(d: !DocOf(n, t), name: string, want: Nat): Bit = let
    val folds = fold_count(d)
    val ok = folds = want
    val () = println!("event=fold_edit case=", name, " folds=", folds, " want=", want, " ok=", ok)
in
    if ok then 0 else 1
end

(* The fold after the edit, after its undo and after its redo; the document is released. *)
fun edit_undo_redo(d: Doc, edited: string, undone: string, redone: string): natLte(3) = let
    var d = d
    val e1 = target_wrong(d, edited)
    val () = doc_undo(d)
    val e2 = target_wrong(d, undone)
    val () = doc_redo(d)
    val e3 = target_wrong(d, redone)
    val () = doc_free(d)
in
    e1 + e2 + e3
end

fun insert_above(): natLte(3) = let
    var d = open_folded()
    val () = put_at(d, 0, "yeni satir\n")
in
    edit_undo_redo(d, "insert_above", "insert_above_undo", "insert_above_redo")
end

fun insert_at_heading(): natLte(3) = let
    var d = open_folded()
    val at = at_line(d, TARGET)
    val () = put_at(d, at, "araya giren satir\n")
in
    edit_undo_redo(d, "insert_at_heading", "insert_at_heading_undo", "insert_at_heading_redo")
end

fun delete_above(): natLte(3) = let
    var d = open_folded()
    val a = at_line(d, "ust govde")
    val b = at_line(d, TARGET)
    val () = doc_delete_range(d, a, b)
in
    edit_undo_redo(d, "delete_above", "delete_above_undo", "delete_above_redo")
end

fun edit_below(): natLte(3) = let
    var d = open_folded()
    val at = at_line(d, "# Son")
    val () = put_at(d, at, "alta satir\n")
in
    edit_undo_redo(d, "insert_below", "insert_below_undo", "insert_below_redo")
end

fun delete_below(): natLte(3) = let
    var d = open_folded()
    val a = at_line(d, "# Son")
    val b = at_line(d, "son govde")
    val () = doc_delete_range(d, a, b)
in
    edit_undo_redo(d, "delete_below", "delete_below_undo", "delete_below_redo")
end

fun replace_above(): natLte(3) = let
    var d = open_folded()
    val a = at_line(d, "ust govde")
    val b = at_line(d, TARGET)
    val () = select(d, a, b)
    val () = put(d, "secimin yerine gelen\niki satir\n")
in
    edit_undo_redo(d, "replace_above", "replace_above_undo", "replace_above_redo")
end

fun wrap_above(): natLte(3) = let
    var d = open_folded()
    val a = at_line(d, "ust govde")
    val b = min(doc_text_len(d), a + 3)
    val () = select(d, a, b)
    val () = doc_wrap(d, "**", 2, "**", 2)
in
    edit_undo_redo(d, "wrap_above", "wrap_above_undo", "wrap_above_redo")
end

fun wrap_caret_above(): natLte(3) = let
    var d = open_folded()
    val at = at_line(d, "ust govde")
    val () = doc_set_caret_move(d, at)
    val () = doc_wrap(d, "==", 2, "==", 2)
in
    edit_undo_redo(d, "wrap_caret", "wrap_caret_undo", "wrap_caret_redo")
end

(* Five typed letters are one undo step. *)
fun typed_above(): natLte(3) = let
    var d = open_folded()
    val at = at_line(d, "ust govde")
    val () = doc_set_caret_move(d, at)
    val () = (put(d, "a"); put(d, "b"); put(d, "c"); put(d, "d"); put(d, "e"))
in
    edit_undo_redo(d, "typed_above", "typed_above_undo", "typed_above_redo")
end

(* The caret has left the edit before the undo. *)
fun caret_moved(): natLte(3) = let
    var d = open_folded()
    val at = at_line(d, "ust govde")
    val () = put_at(d, at, "yeni satir\n")
    val len = doc_text_len(d)
    val () = doc_set_caret_move(d, len)
in
    edit_undo_redo(d, "caret_moved", "caret_moved_undo", "caret_moved_redo")
end

(* Letters typed inside the heading come after the place of its fold. *)
fun typed_in_heading(): natLte(3) = let
    var d = open_folded()
    val at = min(doc_text_len(d), at_line(d, TARGET) + 3)
    val () = put_at(d, at, "Yeni ")
    val e1 = folded_wrong(d, "typed_in_heading", "## Yeni Hedef", 0)
    val () = doc_undo(d)
    val e2 = target_wrong(d, "typed_in_heading_undo")
    val () = doc_redo(d)
    val e3 = folded_wrong(d, "typed_in_heading_redo", "## Yeni Hedef", 0)
    val () = doc_free(d)
in
    e1 + e2 + e3
end

(* A heading folded between the undo and the redo. *)
fun folded_before_redo(): Bit = let
    var d: Doc = doc_open()
    val () = put(d, SOURCE)
    val () = put_at(d, 0, "yeni satir\n")
    val () = doc_undo(d)
    val () = fold_line(d, TARGET, 0)
    val () = doc_redo(d)
    val e = target_wrong(d, "folded_before_redo")
    val () = doc_free(d)
in
    e
end

(* A fold inside the deleted range goes; one outside it stays on its heading. *)
fun delete_over_fold(): natLte(2) = let
    var d = open_folded()
    val () = fold_line(d, "# Son", 0)
    val a = at_line(d, "ust govde")
    val b = at_line(d, "# Son")
    val () = doc_delete_range(d, a, b)
    val e1 = folded_wrong(d, "delete_over_fold", "# Son", 0)
    val len = doc_text_len(d)
    val () = doc_delete_range(d, 0, len)
    val e2 = folds_left_wrong(d, "delete_all", 0)
    val () = doc_free(d)
in
    e1 + e2
end

(* The whole text replaced by another (the merge window does this): no fold survives. *)
fun replace_whole(): natLte(3) = let
    var d = open_folded()
    val len = doc_text_len(d)
    val () = select(d, 0, len)
    val () = put(d, "# Baska\nmetin\n")
    val e1 = folds_left_wrong(d, "replace_whole", 0)
    val () = doc_undo(d)
    val e2 = folds_left_wrong(d, "replace_whole_undo", 0)
    val () = doc_redo(d)
    val e3 = folds_left_wrong(d, "replace_whole_redo", 0)
    val () = doc_free(d)
in
    e1 + e2 + e3
end

fun load_bytes(d: &Doc >> Doc, b: Buf): void =
    case+ doc_note_admit(b) of
    | ~NoteAdmitted(note) => doc_load_note(d, "not.md", note)
    | ~NoteInvalidUtf8() => ()

(* A note read again from the disk opens unfolded. *)
fun load_again(): Bit = let
    var d = open_folded()
    var b = buf_make(64)
    val () = doc_text(d, b)
    val () = load_bytes(d, b)
    val e = folds_left_wrong(d, "load_again", 0)
    val () = doc_free(d)
in
    e
end

#define PART "# Es\ngovde\n"

#define TWO_PARTS "# Es\ngovde\n# Es\ngovde\n"

(* Equal parts: the text alone does not say which one the undone edit was; the carets do. *)
fun equal_before(): natLte(2) = let
    var d = open_with(TWO_PARTS, PART, 1)
    val () = put_at(d, 0, PART)
    val e1 = folded_wrong(d, "equal_before", PART, 2)
    val () = doc_undo(d)
    val e2 = folded_wrong(d, "equal_before_undo", PART, 1)
    val () = doc_free(d)
in
    e1 + e2
end

fun equal_after(): natLte(3) = let
    var d = open_with(TWO_PARTS, PART, 0)
    val len = doc_text_len(d)
    val () = put_at(d, len, PART)
    val e1 = folded_wrong(d, "equal_after", PART, 0)
    val () = doc_undo(d)
    val e2 = folded_wrong(d, "equal_after_undo", PART, 0)
    val () = doc_redo(d)
    val e3 = folded_wrong(d, "equal_after_redo", PART, 0)
    val () = doc_free(d)
in
    e1 + e2 + e3
end

fun equal_cut(): natLte(3) = let
    var d = open_with(TWO_PARTS, PART, 1)
    val second = max(0, place_of(d, PART, 1))
    val () = select(d, 0, second)
    val () = doc_backspace(d)
    val e1 = folded_wrong(d, "equal_cut", PART, 0)
    val () = doc_undo(d)
    val e2 = folded_wrong(d, "equal_cut_undo", PART, 1)
    val () = doc_redo(d)
    val e3 = folded_wrong(d, "equal_cut_redo", PART, 0)
    val () = doc_free(d)
in
    e1 + e2 + e3
end

implement main0() = let
    val before = mem_live()
    val edits = insert_above() + insert_at_heading() + delete_above()
    val below = edit_below() + delete_below()
    val replaced = replace_above() + wrap_above() + wrap_caret_above()
    val carets = typed_above() + caret_moved() + typed_in_heading() + folded_before_redo()
    val dropped = delete_over_fold() + replace_whole() + load_again()
    val equals = equal_before() + equal_after() + equal_cut()
    val leak = (if ieq(before, mem_live()) then 0 else 1): Bit
    val errors = ((edits + below) + (replaced + carets)) + ((dropped + equals) + leak)
    val () = println!("event=fold_edit_contracts errors=", errors)
in
    if igt(errors, 0) then exit(1) else ()
end
