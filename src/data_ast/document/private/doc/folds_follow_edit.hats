(* A fold belongs to the line it starts at. An edit leaves the folds before it, moves those after it
   and drops those whose line began inside the cut; the one line start it can touch and keep is at
   its own start or right after the cut. *)
datatype FoldTouched =
    | NoFoldTouched
    (* the line that begins where the edit does *)
    | FoldAtStart
    (* the line that begins right after the cut *)
    | FoldAtFinish

(* A fold in [at, at + del]. When both ends hold one, the cut took whole lines: the line at the
   start is gone and the one after the cut takes its place, so the finish wins. *)
fn fold_touch(off: Sz, at: Sz, stop: Sz, so_far: FoldTouched):<> FoldTouched =
    if off = at then (
        case+ so_far of
        | NoFoldTouched() => FoldAtStart()
        | FoldAtStart() => FoldAtStart()
        | FoldAtFinish() => FoldAtFinish()
    ) else if off = stop then
        FoldAtFinish()
    else
        so_far

(* One pass over the words with a read cursor r and a write cursor w <= r: words before the edit
   stay, words after it move by ins - del, words in [at, at + del] leave the table and are only
   noted. The result is the number of words kept. *)
fun folds_edit_at
    {c,m,r,w:nat | m <= c; m <= SZ_MAX; 4 * r <= m; w <= r}
    {a,x,y:nat | a + x + y <= DOC_TEXT_MAX}
    .<m-4*r>.
(
    b: !BufN(c),
    m: int(m),
    r: int(r),
    w: int(w),
    at: int(a),
    del: int(x),
    ins: int(y),
    touched: FoldTouched
):<1> [k:nat | 4 * k <= m] @(int(k), FoldTouched) =
    if 4 * r + 4 <= m then let
        val off = stored_size("fold_offset", bufn_get32(b, r))
        val stop = arith_add(at, del)
    in
        if off < at then let
            val () = bufn_set32(b, w, off)
        in
            folds_edit_at(b, m, r + 1, w + 1, at, del, ins, touched)
        end else if off > stop then let
            val () = bufn_set32(b, w, arith_add(off, arith_sub(ins, del)))
        in
            folds_edit_at(b, m, r + 1, w + 1, at, del, ins, touched)
        end else
            folds_edit_at(b, m, r + 1, w, at, del, ins, fold_touch(off, at, stop, touched))
    end else
        @(w, touched)

fun folds_edit{nD1,tD1:nat}{a,x,y:nat | a + x + y <= DOC_TEXT_MAX}(
    d: !DocOf(nD1, tD1),
    at: int(a),
    del: int(x),
    ins: int(y)
):<1> FoldTouched =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.folds)
            val m = bufn_len(s.folds)
            val @(kept, touched) = folds_edit_at(s.folds, m, 0, 0, at, del, ins, NoFoldTouched())
            val () = bufn_set_len(s.folds, 4 * kept)
            val () = buf_unindex_var(s.folds)
        in
            fold@(d);
            touched
        end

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

(* Where the touched fold goes (~1: nowhere). An insertion pushes its line to the start of the line
   that now holds what stood at `at`. A cut keeps the line at its start while some of it is left,
   and the line after it unless that one now continues the line before. *)
fun fold_landing{nD1,tD1:nat}{a,x,y:nat | a + x + y <= DOC_TEXT_MAX}(
    d: !DocOf(nD1, tD1),
    at: int(a),
    del: int(x),
    ins: int(y),
    touched: FoldTouched
):<1> [p:int | ~1 <= p; p <= DOC_TEXT_MAX] int(p) =
    case+ touched of
    | NoFoldTouched() => ~1
    | FoldAtStart() =>
        if del = 0 then
            line_start_at(d, arith_add(at, ins))
        else if line_outlives_cut(d, at, del) then
            at
        else
            ~1
    | FoldAtFinish() => if line_start_at(d, at) = at then at else ~1

implement folds_apply_edit(d, at, del_bytes, ins_bytes) = let
    val touched = folds_edit(d, at, del_bytes, ins_bytes)
    val landing = fold_landing(d, at, del_bytes, ins_bytes, touched)
in
    if landing >= 0 then fold_push(d, landing) else ()
end
