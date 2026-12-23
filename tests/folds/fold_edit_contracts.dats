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

(* BUG-051: a fold stays on its heading after an edit. *)

#include "folds/fold_checks.hats"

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
    val () = pending_work_publish(doc_free(d))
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
    val () = pending_work_publish(doc_free(d))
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
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2
end

(* The whole text replaced by another (the merge window does this): no fold survives; the undo brings
   the folded heading back folded. *)
fun replace_whole(): natLte(3) = let
    var d = open_folded()
    val len = doc_text_len(d)
    val () = select(d, 0, len)
    val () = put(d, "# Baska\nmetin\n")
    val e1 = folds_left_wrong(d, "replace_whole", 0)
    val () = doc_undo(d)
    val e2 = target_wrong(d, "replace_whole_undo")
    val () = doc_redo(d)
    val e3 = folds_left_wrong(d, "replace_whole_redo", 0)
    val () = pending_work_publish(doc_free(d))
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
    val () = pending_work_publish(doc_free(d))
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
    val () = pending_work_publish(doc_free(d))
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
    val () = pending_work_publish(doc_free(d))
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
    val () = pending_work_publish(doc_free(d))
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
