(* A fold belongs to the line it starts at. An edit leaves the folds before it, moves those after it
   and drops those whose line began inside the cut (fold_column_edit). The one line start it can
   touch and keep is at its own start or right after the cut; where that line goes is asked of the
   text. *)

(* Is the line that an edit touched folded? *)
datatype LineFold =
    | LineFolded
    | LineNotFolded

(* Where the line holding the byte p starts. *)
fun line_start_at{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: DocPos):<1> Sz =
    doc_line_start(d, doc_line_of(d, p))

(* Does the line that begins at `at` keep some of its bytes when the n bytes there are cut? *)
fun line_outlives_cut{nD1,tD1:nat}{a,x:nat | a + x <= DOC_TEXT_MAX}(
    d: !DocOf(nD1, tD1),
    at: int(a),
    n: int(x)
):<1> bool = let
    val finish = line_finish(d, d_nlines(d), doc_line_of(d, at))
in
    arith_add(at, n) < drop_last(d, at, finish, CHAR_LF)
end

(* What a cut leaves of the folds it met: the line they belong to then begins at the cut. *)
datatype CutFold =
    | CutKeepsFold
    | CutDropsFold

(* Asked while the cut bytes are still in the text: the line at the start of the cut stays while some
   of it is left, and the line after it unless that one now continues the line before. *)
fun cut_fold{nD1,tD1:nat}{a,x:nat | a + x <= tD1; tD1 <= DOC_TEXT_MAX}(
    d: !DocOf(nD1, tD1),
    at: int(a),
    del: int(x),
    touched: FoldTouched
):<1> CutFold =
    case+ touched of
    | NoFoldTouched() => CutDropsFold()
    | FoldAtStart() =>
        if line_outlives_cut(d, at, del) then
            CutKeepsFold()
        else
            CutDropsFold()
    | FoldAtFinish() =>
        if line_start_at(d, at) = at then
            CutKeepsFold()
        else
            CutDropsFold()

(* The places the cut met are all at `at` now: one fold stays there, or none. *)
fun cut_fold_settle{t:nat}{a:nat | a <= t; t <= DOC_TEXT_MAX}(
    folds: &FoldColumn(t) >> _,
    at: int(a),
    met: CutFold
):<1> void =
    case+ met of
    | CutKeepsFold() => let
            val () = fold_column_drop(folds, at)
        in
            fold_column_push(folds, at)
        end
    | CutDropsFold() => fold_column_drop(folds, at)

(* The folds leave the document as they are once the del bytes at `at` are cut from its text. *)
fun folds_cut{nD1,tD1:nat}{a:nat}{x:pos | a + x <= tD1; tD1 <= DOC_TEXT_MAX}(
    d: !DocOf(nD1, tD1),
    at: int(a),
    del: int(x)
):<1> FoldColumn(tD1 - x) = let
    var folds = folds_take(d)
    val met = cut_fold(d, at, del, fold_column_touched(folds, at, del))
    val () = fold_column_edit(folds, at, del, 0)
    val () = cut_fold_settle(folds, at, met)
in
    folds
end

(* The folds of a text that takes ins bytes in at `at`. The insertion pushes the line that begins
   there on, so its fold leaves the column: line_fold_put brings it back once the new text and its
   lines are there. *)
fun folds_insert{t:nat | t <= DOC_TEXT_MAX}{a,y:nat | a <= t; y <= SZ_MAX}(
    folds: &FoldColumn(t) >> FoldColumn(t + y),
    at: int(a),
    ins: int(y)
):<1> LineFold = let
    val folded = fold_column_has(folds, at)
    val () = fold_column_edit(folds, at, 0, ins)
in
    if folded then let
        val () = fold_column_drop(folds, at)
    in
        LineFolded()
    end else
        LineNotFolded()
end

(* The fold of the line that holds what an edit put at p. *)
fun line_fold_put{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: LineFold, p: DocPos):<1> void =
    case+ line of
    | LineFolded() => fold_add(d, line_start_at(d, p))
    | LineNotFolded() => ()
