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

(* BUG-055: a folded part that was deleted comes back folded with its text; what the user folded or
   unfolded in between stays as it is. The last case edits a note at random. *)

#include "folds/fold_checks.hats"

(* Folded exactly on the wanted ones of the two headings. *)
fun pair_wrong{n,t:nat}(d: !DocOf(n, t), name: string, target: natLte(1), son: natLte(1)): Bit = let
    val p = place_of(d, TARGET, 0)
    val q = place_of(d, "# Son", 0)
    val has_p = (
        if p >= 0 then
            (if fold_has(d, p) then 1 else 0)
        else
            ~1
    ): int
    val has_q = (
        if q >= 0 then
            (if fold_has(d, q) then 1 else 0)
        else
            ~1
    ): int
    val folds = fold_count(d)
    val ok = ieq(has_p, target) andalso ieq(has_q, son) andalso folds = target + son
    val () = println!(
        "event=fold_restore case=",
        name,
        " target=",
        has_p,
        " son=",
        has_q,
        " folds=",
        folds,
        " ok=",
        ok
    )
in
    if ok then 0 else 1
end

fun cut_lines(d: &Doc >> Doc, from: string, to: string): void = let
    val a = at_line(d, from)
    val b = at_line(d, to)
in
    doc_delete_range(d, a, b)
end

fun unfold_line{n,t:nat}(d: !DocOf(n, t), mark: string): void = let
    val p = at_line(d, mark)
in
    fold_del(d, p)
end

fun part_cut(): natLte(4) = let
    var d = open_folded()
    val () = cut_lines(d, TARGET, "# Son")
    val () = doc_undo(d)
    val e1 = target_wrong(d, "part_cut_undo")
    val () = doc_redo(d)
    val e2 = folds_left_wrong(d, "part_cut_redo", 0)
    val () = doc_undo(d)
    val e3 = target_wrong(d, "part_cut_undo_again")
    val () = (doc_redo(d); doc_undo(d))
    val e4 = target_wrong(d, "part_cut_undo_third")
    val () = pending_work_publish(doc_free(d))
in
    (e1 + e2) + (e3 + e4)
end

(* The heading's text without its line end, and a cut from the middle of the line above. *)
fun title_cut(): natLte(2) = let
    var d = open_folded()
    val a = at_line(d, TARGET)
    val stop = min(doc_text_len(d), a + 8)
    val () = doc_delete_range(d, a, stop)
    val () = doc_undo(d)
    val e1 = target_wrong(d, "title_cut_undo")
    val from = min(doc_text_len(d), at_line(d, "ust govde") + 4)
    val until = min(doc_text_len(d), a + 3)
    val () = doc_delete_range(d, from, until)
    val () = doc_undo(d)
    val e2 = target_wrong(d, "cut_into_heading_undo")
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2
end

fun part_replaced(name: string, by: string): natLte(3) = let
    var d = open_folded()
    val () = fold_line(d, "# Son", 0)
    val a = at_line(d, TARGET)
    val b = at_line(d, "# Son")
    val () = select(d, a, b)
    val () = put(d, by)
    val () = doc_undo(d)
    val e1 = pair_wrong(d, name, 1, 1)
    val () = doc_redo(d)
    val e2 = (if fold_count(d) = 1 then 0 else 1): Bit
    val () = doc_undo(d)
    val e3 = pair_wrong(d, name, 1, 1)
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2 + e3
end

(* Another heading folded, or unfolded, between the cut and its undo. *)
fun toggled_between(): natLte(4) = let
    var d = open_folded()
    val () = cut_lines(d, TARGET, "# Son")
    val () = fold_line(d, "# Son", 0)
    val () = doc_undo(d)
    val e1 = pair_wrong(d, "folded_between", 1, 1)
    val () = cut_lines(d, TARGET, "# Son")
    val () = unfold_line(d, "# Son")
    val () = doc_undo(d)
    val e2 = pair_wrong(d, "unfolded_between", 1, 0)
    val () = unfold_line(d, TARGET)
    val () = doc_redo(d)
    val () = doc_undo(d)
    val e3 = pair_wrong(d, "unfolded_before_redo", 0, 0)
    val () = fold_line(d, TARGET, 0)
    val a = at_line(d, TARGET)
    val stop = min(doc_text_len(d), a + 1)
    val () = doc_delete_range(d, a, stop)
    val () = unfold_line(d, "# Hedef")
    val () = doc_undo(d)
    val e4 = pair_wrong(d, "unfolded_line_cut_at_start", 0, 0)
    val () = pending_work_publish(doc_free(d))
in
    (e1 + e2) + (e3 + e4)
end

(* The heading joined to the line before it, by a backspace or by a cut from inside that line, then
   undone, redone and undone. The heading is folded before the join, or it is not. *)
datatype JoinBy =
    | JoinBackspace
    | JoinCut

fun join_target(d: &Doc >> Doc, by: JoinBy): void = let
    val at = at_line(d, TARGET)
in
    case+ by of
    | JoinBackspace() => (doc_set_caret_move(d, at); doc_backspace(d))
    | JoinCut() => doc_delete_range(d, max(0, at - 3), at)
end

fun keep_folded{n,t:nat}(d: !DocOf(n, t), folds: natLte(1)): void =
    if folds = 0 then unfold_line(d, TARGET) else ()

fun joined_undo(name: string, text: string, by: JoinBy, folds: natLte(1)): natLte(4) = let
    var d = open_with(text, TARGET, 0)
    val () = keep_folded(d, folds)
    val () = join_target(d, by)
    val e1 = folds_left_wrong(d, name, 0)
    val () = doc_undo(d)
    val e2 = pair_wrong(d, name, folds, 0)
    val () = doc_redo(d)
    val e3 = folds_left_wrong(d, name, 0)
    val () = doc_undo(d)
    val e4 = pair_wrong(d, name, folds, 0)
    val () = pending_work_publish(doc_free(d))
in
    (e1 + e2) + (e3 + e4)
end

fun joins(): natLte(24) = let
    val text = joined_undo("joined_to_text", SOURCE, JoinBackspace(), 1)
    val heading = joined_undo("joined_to_heading", TWO_HEADINGS, JoinBackspace(), 1)
    val cut = joined_undo("cut_to_heading", SOURCE, JoinCut(), 1)
    val open_text = joined_undo("open_joined_to_text", SOURCE, JoinBackspace(), 0)
    val open_heading = joined_undo("open_joined_to_heading", TWO_HEADINGS, JoinBackspace(), 0)
    val open_cut = joined_undo("open_cut_to_heading", SOURCE, JoinCut(), 0)
in
    (text + heading + cut) + (open_text + open_heading + open_cut)
end

(* The heading right after the returned bytes was there all along: unfolded in between, it stays
   unfolded. So does one whose own first byte was typed and undone. *)
fun unfolded_at_edge(): natLte(2) = let
    var d = open_folded()
    val () = cut_lines(d, "ust govde", TARGET)
    val () = unfold_line(d, TARGET)
    val () = doc_undo(d)
    val e1 = pair_wrong(d, "unfolded_after_cut", 0, 0)
    val () = fold_line(d, TARGET, 0)
    val at = at_line(d, TARGET)
    val () = put_at(d, at, "#")
    val () = unfold_line(d, "### Hedef")
    val () = doc_undo(d)
    val e2 = pair_wrong(d, "unfolded_after_typing", 0, 0)
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2
end

(* The heading is the last line and has no line end: it comes back at the end of the text. *)
fun joined_at_end(): Bit = let
    var d = open_with("ust\n## Hedef", "## Hedef", 0)
    val () = doc_set_caret_move(d, 4)
    val () = doc_backspace(d)
    val () = doc_undo(d)
    val folds = fold_count(d)
    val has = fold_has(d, 4)
    val e = (if folds = 1 andalso has then 0 else 1): Bit
    val () = println!("event=fold_restore case=joined_at_end errors=", e)
    val () = pending_work_publish(doc_free(d))
in
    e
end

fun many_steps(): natLte(4) = let
    var d = open_folded()
    val () = fold_line(d, "# Son", 0)
    val () = put_at(d, 0, "yeni satir\n")
    val () = cut_lines(d, TARGET, "# Son")
    val len = doc_text_len(d)
    val () = put_at(d, len, "son satir\n")
    val () = cut_lines(d, "# Son", "son satir")
    val e1 = folds_left_wrong(d, "many_steps", 0)
    val () = (doc_undo(d); doc_undo(d); doc_undo(d))
    val e2 = pair_wrong(d, "many_steps_undo", 1, 1)
    val () = doc_undo(d)
    val e3 = pair_wrong(d, "many_steps_undo_all", 1, 1)
    val () = (doc_redo(d); doc_redo(d); doc_redo(d); doc_redo(d))
    val () = (doc_undo(d); doc_undo(d); doc_undo(d); doc_undo(d))
    val e4 = pair_wrong(d, "many_steps_again", 1, 1)
    val () = pending_work_publish(doc_free(d))
in
    (e1 + e2) + (e3 + e4)
end

(* Folding is no step of its own: the undo after it takes back the text written before it. *)
fun fold_is_no_step(): Bit = let
    var d = open_folded()
    val () = unfold_line(d, TARGET)
    val () = fold_line(d, TARGET, 0)
    val () = doc_undo(d)
    val len = doc_text_len(d)
    val folds = fold_count(d)
    val ok = len = 0 andalso folds = 0
    val () = println!("event=fold_restore case=fold_is_no_step ok=", ok)
    val () = pending_work_publish(doc_free(d))
in
    if ok then 0 else 1
end

fun put_headings{k:nat} .<k>. (d: &Doc >> Doc, k: int(k)): void =
    if k > 0 then let
        val () = put(d, "# A\nb\n")
    in
        put_headings(d, k - 1)
    end else
        ()

fun fold_lines{n,t:nat}{k:nat | k <= 4096} .<k>. (d: !DocOf(n, t), k: int(k)): void =
    if k > 0 then let
        val () = fold_add(d, 6 * (k - 1))
    in
        fold_lines(d, k - 1)
    end else
        ()

(* The bytes one undo step of the same note holds. *)
fun step_bytes(folds: natLte(4096)): Nat = let
    var d: Doc = doc_open()
    val () = put_headings(d, 1000)
    val () = fold_lines(d, folds)
    val () = put_at(d, 1, "x ")
    val before = mem_live()
    val () = put(d, "y ")
    val held = mem_live()
    val () = pending_work_publish(doc_free(d))
in
    max(0, held - before)
end

(* A kept table costs its words and nothing more; a note without folds keeps none. All else the step
   holds is alike in the three. *)
fun step_cost(): Bit = let
    val none = step_bytes(0)
    val one = step_bytes(1)
    val many = step_bytes(1000)
    val ok = none > 0 andalso one - none = 4 andalso many - none = 4000
    val () = println!(
        "event=fold_restore case=step_cost folds_0=",
        none,
        " folds_1=",
        one,
        " folds_1000=",
        many,
        " ok=",
        ok
    )
in
    if ok then 0 else 1
end

(* ---- random edits ---- *)
typedef Seed = natLt(65536)

fn seed_next(s: Seed): Seed = arith_nmod(arith_add(arith_mul(s, 1103), 12345), 65536)

(* The high bits: the low ones of this sequence repeat soon. *)
fn seed_pick{m:pos | m <= 4096}(s: Seed, m: int(m)): natLt(m) = arith_nmod(arith_ndiv(s, 8), m)

fun random_line{n,t:nat}(d: !DocOf(n, t), s: Seed): DocPos = let
    val lines = min(4096, max(1, doc_nlines(d)))
in
    doc_line_start(d, seed_pick(s, lines))
end

fun random_place{n,t:nat}(d: !DocOf(n, t), s: Seed): DocPos = let
    val len = min(4095, doc_text_len(d))
in
    seed_pick(s, len + 1)
end

fun random_text(s: Seed): string =
    case+ seed_pick(s, 8) of
    | 0 => "\n"
    | 1 => "#"
    | 2 => "# Ek\nek govde\n"
    | 3 => "x"
    | 4 => "bir\niki"
    | 5 => "## "
    | 6 => "\n## Alt\nalt\n"
    | _ => "govde\n"

fun random_cut(d: &Doc >> Doc, a: DocPos, b: DocPos): void =
    doc_delete_range(d, min(a, b), max(a, b))

fun random_step(d: &Doc >> Doc, s: Seed, s1: Seed, s2: Seed): void = let
    val line = random_line(d, s1)
    val other = random_line(d, s2)
    val place = random_place(d, s1)
    val near = min(doc_text_len(d), place + seed_pick(s2, 24))
in
    case+ seed_pick(s, 16) of
    | 0 => put_at(d, line, random_text(s2))
    | 1 => put_at(d, line, random_text(s2))
    | 2 => put_at(d, place, random_text(s2))
    | 3 => put_at(d, place, "# Yeni\nyeni govde\n")
    | 4 => random_cut(d, place, near)
    | 5 => let
            val stop = min(doc_text_len(d), line + seed_pick(s2, 24))
        in
            random_cut(d, line, stop)
        end
    | 6 => (
            if seed_pick(s1, 4) = 0 then
                random_cut(d, line, other)
            else
                fold_add(d, line)
        )
    | 7 => fold_add(d, line)
    | 8 => fold_add(d, other)
    | 9 => fold_del(d, line)
    | 10 => (doc_set_caret_move(d, line); doc_backspace(d))
    | 11 => (select(d, place, near); put(d, random_text(s1)))
    | 12 => (select(d, line, near); doc_wrap(d, "**", 2, "**", 2))
    | 13 => doc_redo(d)
    | 14 => doc_undo(d)
    | _ => put_at(d, place, "\n# Son ek\nson ek govde\n")
end

(* The folds that start a line, from line i on, and the found ones before it. *)
fun folds_on_lines{n,t:nat}{l,i,c:nat | c <= i; i <= l; l <= DOC_LINE_MAX} .<l-i>. (
    d: !DocOf(n, t),
    lines: int(l),
    i: int(i),
    found: int(c)
): natLte(l) =
    if i < lines then let
        val here = (if fold_has(d, doc_line_start(d, i)) then 1 else 0): Bit
    in
        folds_on_lines(d, lines, i + 1, found + here)
    end else
        found

(* Every word of the table is a line start and none is there twice: the lines that are folded are
   as many as the words. *)
fun random_run{k:nat | k <= 100000} .<k>. (d: &Doc >> Doc, k: int(k), s: Seed, most: Nat): Bit =
    if k > 0 then let
        val s1 = seed_next(s)
        val s2 = seed_next(s1)
        val () = random_step(d, s, s1, s2)
        val words = fold_count(d)
        val lines = doc_nlines(d)
        val on_lines = folds_on_lines(d, lines, 0, 0)
    in
        if words = on_lines then
            random_run(d, k - 1, seed_next(s2), max(most, words))
        else let
            val () = println!(
                "event=fold_restore case=random status=failed left=",
                k,
                " kind=",
                seed_pick(s, 16),
                " words=",
                words,
                " on_lines=",
                on_lines
            )
        in
            1
        end
    end else let
        val () = println!(
            "event=fold_restore case=random lines=",
            doc_nlines(d),
            " most_folds=",
            most,
            " ok=true"
        )
    in
        0
    end

fun random_edits(seed: Seed): Bit = let
    var d = open_folded()
    val e = random_run(d, 4000, seed, 0)
    val () = pending_work_publish(doc_free(d))
in
    e
end

implement main0() = let
    val before = mem_live()
    val cuts = part_cut() + title_cut()
    val replaced =
        part_replaced("replaced_by_word", "x") + part_replaced("replaced_by_lines", "bir\niki\n")
    val steps = toggled_between() + many_steps() + fold_is_no_step()
    val edges = joins() + unfolded_at_edge() + joined_at_end()
    val cost = step_cost()
    val random = random_edits(1) + random_edits(4242) + random_edits(31337)
    val leak = (if ieq(before, mem_live()) then 0 else 1): Bit
    val errors = ((cuts + replaced) + (steps + edges)) + ((cost + random) + leak)
    val () = println!("event=fold_restore_contracts errors=", errors, " leak=", leak)
in
    if igt(errors, 0) then exit(1) else ()
end
