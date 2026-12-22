staload "foundation/arith.sats"

(* A place in a text of t bytes. *)
typedef TextPlace(t:int) = [p:nat | p <= t] int(p)

(* The folded lines of a text of t bytes: n places where a folded line starts, none past the text,
   in no order and none twice. The bound is the type of the elements, so a stored place is read back
   as one with no test, and an edit of the text states here what becomes of it. A text without folds
   holds no storage. *)
datavtype FoldColumnOf(int,int) =
    | {t:nat} FoldsNone(t, 0) of ()
    | {t:nat}{n,c:nat | n <= c; c <= SZ_MAX}{l:addr} FoldsHeld(t, n) of (
          array_v(TextPlace(t), l, c), mfree_gc_v(l) | ptr(l),
          int(c),
          int(n)
      )

vtypedef FoldColumn(t:int) = [n:nat] FoldColumnOf(t, n)

(* The folded lines a cut [at, at + del] meets: the only one it can keep begins at its start or right
   after it. *)
datatype FoldTouched =
    | NoFoldTouched
    (* the line that begins where the cut does *)
    | FoldAtStart
    (* the line that begins right after the cut *)
    | FoldAtFinish

fun fold_column_free{t:nat}(folds: FoldColumn(t)):<1> void
fun fold_column_count{t,n:nat}(folds: !FoldColumnOf(t, n)):<> [n <= SZ_MAX] int(n)
fun fold_column_at{t,n:nat}{i:nat | i < n}(
    folds: !FoldColumnOf(t, n),
    i: int(i)
):<!ntm> TextPlace(t)
fun fold_column_has{t:nat}(folds: !FoldColumn(t), place: Sz):<!ntm> bool
(* A place the column does not hold yet. *)
fun fold_column_push{t:nat}(folds: &FoldColumn(t) >> _, place: TextPlace(t)):<1> void
(* Every fold at the place leaves the column. *)
fun fold_column_drop{t:nat}(folds: &FoldColumn(t) >> _, place: Sz):<1> void
(* The same places in storage of their own, just as large as they need, for a text at least as
   long. *)
fun fold_column_copy{t,u:nat | t <= u}(folds: !FoldColumn(t)):<1> FoldColumn(u)
(* Which folds are in [at, at + del]. When both ends hold one, the cut took whole lines: the line at
   the start is gone and the one after the cut takes its place, so the finish wins. *)
fun fold_column_touched{t:nat | t <= SZ_MAX}{a,x:nat | a + x <= t}(
    folds: !FoldColumn(t),
    at: int(a),
    del: int(x)
):<!ntm> FoldTouched
(* The text gives del bytes at `at` up for ins bytes: the places after them move along, and a place
   in [at, at + del] becomes `at`, where no other place can come to be. *)
fun fold_column_edit{t:nat | t <= SZ_MAX}{a,x,y:nat | a + x <= t; y <= SZ_MAX}(
    folds: &FoldColumn(t) >> FoldColumn(t - x + y),
    at: int(a),
    del: int(x),
    ins: int(y)
):<1> void
