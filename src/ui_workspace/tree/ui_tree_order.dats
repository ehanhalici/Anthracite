#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "effect/need.sats"
staload "data_text/utf8/utf8.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree_order.sats"
staload "foundation/arith.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict): names are
   Bufs (a length is a size), a scalar value is below 2^21 and a comparison is -1, 0 or 1. *)
#include "foundation/arith_strict.hats"

(* The result of a comparison. *)
typedef Cmp = [r:int | ~1 <= r; r <= 1] int(r)

implement tree_sort_stamp(sort) =
    case+ sort of
    | SortNameAsc() => StampNone()
    | SortNameDesc() => StampNone()
    | SortModifiedNew() => StampModified()
    | SortModifiedOld() => StampModified()
    | SortCreatedNew() => StampCreated()
    | SortCreatedOld() => StampCreated()

(* ---- Letters --------------------------------------------------------------------

   Letter ranks are 1000 + 4 * (place of the Latin letter); ç ğ ö ş ü stand two above
   their base letter and ı two below i. *)
macdef LETTER_BASE = 1000
macdef OTHER_BASE = 2000

fun latin_rank{l:int | 97 <= l; l <= 122}(lower: int(l)): int(1000 + 4 * (l - 97)) =
    LETTER_BASE + 4 * (lower - 97)

(* A rank is at most OTHER_BASE plus a scalar value (below 2^21). *)
typedef Rank = [r:nat | r <= 2100000] int(r)

(* The Turkish letters and the circumflexed vowels outside ASCII. *)
fun turkish_rank(c: Utf8Value): Rank =
    if c = 231 orelse c = 199 then
        latin_rank(99) + 2
    else if c = 287 orelse c = 286 then
        latin_rank(103) + 2
    else if c = 305 then
        latin_rank(105) - 2
    else if c = 304 orelse c = 238 orelse c = 206 then
        latin_rank(105)
    else if c = 246 orelse c = 214 then
        latin_rank(111) + 2
    else if c = 351 orelse c = 350 then
        latin_rank(115) + 2
    else if c = 252 orelse c = 220 then
        latin_rank(117) + 2
    else if c = 226 orelse c = 194 then
        latin_rank(97)
    else if c = 251 orelse c = 219 then
        latin_rank(117)
    else
        OTHER_BASE + c

fun scalar_rank(c: Utf8Value): Rank =
    if c >= 128 then
        turkish_rank(c)
    else if c = 73 then
        latin_rank(105) - 2
    else if c >= 65 then (
        if c <= 90 then
            latin_rank(c + 32)
        else if c < 97 then
            c
        else if c <= 122 then
            latin_rank(c)
        else
            c
    ) else
        c

fun sign_of(a: int, b: int): Cmp =
    if ilt(a, b) then
        ~1
    else if igt(a, b) then
        1
    else
        0

(* ---- Digit runs ----------------------------------------------------------------- *)

fun is_digit_at(b: !Buf, i: int): bool = let
    val c = buf_peek(b, i)
in
    ige(c, 48) andalso ile(c, 57)
end

(* The end of the digit run starting at i. *)
fun digits_end{l,i:nat | i <= l; l <= SZ_MAX} .<l-i>. (
    b: !Buf,
    l: int(l),
    i: int(i)
): [k:nat | i <= k; k <= l] int(k) =
    if i >= l then
        i
    else if is_digit_at(b, i) then
        digits_end(b, l, i + 1)
    else
        i

fun zeros_end{k,i:nat | i <= k; k <= SZ_MAX} .<k-i>. (
    b: !Buf,
    k: int(k),
    i: int(i)
): [z:nat | i <= z; z <= k] int(z) =
    if i >= k then
        i
    else if ieq(buf_peek(b, i), 48) then
        zeros_end(b, k, i + 1)
    else
        i

(* The first n bytes from i and from j, byte by byte. *)
fun bytes_compare{n,i,j:nat | i + n <= SZ_MAX; j + n <= SZ_MAX} .<n>. (
    a: !Buf,
    i: int(i),
    b: !Buf,
    j: int(j),
    n: int(n)
): Cmp =
    if n = 0 then
        0
    else let
        val c = sign_of(buf_peek(a, i), buf_peek(b, j))
    in
        if ine(c, 0) then
            c
        else
            bytes_compare(a, i + 1, b, j + 1, n - 1)
    end

(* Two digit runs by their value: leading zeros dropped, the longer is larger. *)
fun runs_compare{i,k,j,m:nat | i <= k; j <= m; k <= SZ_MAX; m <= SZ_MAX}(
    a: !Buf,
    i: int(i),
    k: int(k),
    b: !Buf,
    j: int(j),
    m: int(m)
): Cmp = let
    val za = zeros_end(a, k, i)
    val zb = zeros_end(b, m, j)
    val na = k - za
    val nb = m - zb
in
    if na < nb then
        ~1
    else if na > nb then
        1
    else
        bytes_compare(a, za, b, zb, na)
end

(* ---- Names ---------------------------------------------------------------------- *)

fun names_from{la,lb,i,j:nat | i <= la; j <= lb; la <= SZ_MAX; lb <= SZ_MAX} .<la-i>. (
    a: !Buf,
    la: int(la),
    i: int(i),
    b: !Buf,
    lb: int(lb),
    j: int(j)
): Cmp =
    if i >= la then
        (if j >= lb then 0 else ~1)
    else if j >= lb then
        1
    else if is_digit_at(a, i) andalso is_digit_at(b, j) then let
        val k = digits_end(a, la, i)
        val m = digits_end(b, lb, j)
        val c = runs_compare(a, i, k, b, j, m)
    in
        if ine(c, 0) then
            c
        else if k > i then
            names_from(a, la, k, b, lb, m)
        else
            0
    end else let
        val x = utf8_advance(a, la, i)
        val y = utf8_advance(b, lb, j)
        val c = sign_of(scalar_rank(x.value), scalar_rank(y.value))
    in
        if ine(c, 0) then
            c
        else
            names_from(a, la, x.next, b, lb, y.next)
    end

(* The length of the shown name: a file's ".md" is not shown. *)
fun shown_length(b: !Buf, kind: FileKind): Sz = let
    val n = buf_len(b)
in
    case+ kind of
    | KindDir() => n
    | KindFile() =>
        if n < 3 then
            n
        else if ends_ci(b, ".md") then
            n - 3
        else
            n
end

(* The whole names byte by byte; the shorter of two equal prefixes first. *)
fun raw_compare(a: !Buf, b: !Buf): Cmp = let
    val na = buf_len(a)
    val nb = buf_len(b)
    val n = (if na < nb then na else nb): Sz
    val c = bytes_compare(a, 0, b, 0, n)
in
    if ine(c, 0) then c else sign_of(na, nb)
end

(* Display names compared as a Turkish reader orders them: letters by the Turkish alphabet
   without case (I is ı, İ is i), runs of digits by their number ("2" before "10"), other
   ASCII before letters, other scripts after them. A file's ".md" does not take part. Names
   that compare equal this way are ordered by their bytes. Negative, 0 or positive. *)
fun tree_name_compare(a: !Buf, akind: FileKind, b: !Buf, bkind: FileKind): Cmp = let
    val c = names_from(a, shown_length(a, akind), 0, b, shown_length(b, bkind), 0)
in
    if ine(c, 0) then c else raw_compare(a, b)
end

(* ---- Entries -------------------------------------------------------------------- *)

fun kind_place(k: FileKind): int =
    case+ k of
      KindDir() => 0
    | KindFile() => 1

fun time_compare(s: lint, ns: int, t: lint, nt: int): Cmp =
    if s < t then
        ~1
    else if s > t then
        1
    else
        sign_of(ns, nt)

(* Two entries of the same kind: the order's key, then the name. *)
fun key_compare(
    sort: TreeSort,
    a: !Buf,
    k: FileKind,
    s: lint,
    ns: int,
    b: !Buf,
    l: FileKind,
    t: lint,
    nt: int
): Cmp = let
    val key = (
        case+ sort of
        | SortNameAsc() => 0
        | SortNameDesc() => ~tree_name_compare(a, k, b, l)
        | SortModifiedNew() => time_compare(t, nt, s, ns)
        | SortModifiedOld() => time_compare(s, ns, t, nt)
        | SortCreatedNew() => time_compare(t, nt, s, ns)
        | SortCreatedOld() => time_compare(s, ns, t, nt)
    ): Cmp
in
    if ine(key, 0) then
        key
    else
        tree_name_compare(a, k, b, l)
end

(* Directories come first in every order. *)
fun entry_compare(
    sort: TreeSort,
    a: !Buf,
    k: FileKind,
    s: lint,
    ns: int,
    b: !Buf,
    l: FileKind,
    t: lint,
    nt: int
): Cmp = let
    val kinds = sign_of(kind_place(k), kind_place(l))
in
    if ine(kinds, 0) then
        kinds
    else
        key_compare(sort, a, k, s, ns, b, l, t, nt)
end

(* ---- Merge sort ----------------------------------------------------------------- *)

(* xs in reverse in front of acc. *)
fun onto{x,y:nat} .<x>. (xs: StampedList(x), acc: StampedList(y)): StampedList(x + y) =
    case+ xs of
    | ~StampedNil() => acc
    | ~StampedCons(name, kind, s, ns, rest) => onto(rest, StampedCons(name, kind, s, ns, acc))

(* Two ordered lists as one, in reverse order. *)
fun merge{a,b,c:nat} .<a+b>. (
    sort: TreeSort,
    l: StampedList(a),
    r: StampedList(b),
    acc: StampedList(c)
): StampedList(a + b + c) =
    case+ l of
    | ~StampedNil() => onto(r, acc)
    | ~StampedCons(ln, lk, ls, lns, lt) => (
            case+ r of
            | ~StampedNil() => onto(StampedCons(ln, lk, ls, lns, lt), acc)
            | ~StampedCons(rn, rk, rs, rns, rt) =>
                if ile(entry_compare(sort, ln, lk, ls, lns, rn, rk, rs, rns), 0) then
                    merge(
                        sort,
                        lt,
                        StampedCons(rn, rk, rs, rns, rt),
                        StampedCons(ln, lk, ls, lns, acc)
                    )
                else
                    merge(
                        sort,
                        StampedCons(ln, lk, ls, lns, lt),
                        rt,
                        StampedCons(rn, rk, rs, rns, acc)
                    )
        )

(* Sorted runs waiting to be merged: m runs holding t entries. *)
datavtype Runs(int,int) =
    | RunsNil(0, 0) of ()
    | {k,m,t:nat} RunsCons(m + 1, t + k) of (StampedList(k), Runs(m, t))

(* Every entry as a run of one. *)
fun singles{n,m,t:nat} .<n>. (xs: StampedList(n), acc: Runs(m, t)): Runs(m + n, t + n) =
    case+ xs of
    | ~StampedNil() => acc
    | ~StampedCons(name, kind, s, ns, rest) =>
        singles(rest, RunsCons(StampedCons(name, kind, s, ns, StampedNil()), acc))

(* One pass: the runs merged two by two, which leaves at most half of them (rounded up). *)
fun pass{m,t,a,b:nat} .<m>. (
    sort: TreeSort,
    rs: Runs(m, t),
    acc: Runs(a, b)
): [c:nat | 2 * c <= 2 * a + m + 1] Runs(c, t + b) =
    case+ rs of
    | ~RunsNil() => acc
    | ~RunsCons(x, rest) => (
            case+ rest of
            | ~RunsNil() => RunsCons(x, acc)
            | ~RunsCons(y, more) =>
                pass(sort, more, RunsCons(onto(merge(sort, x, y, StampedNil()), StampedNil()), acc))
        )

(* Passes until one run is left (bottom-up merge sort: every call is a tail call). *)
fun collapse{m,t:nat} .<m>. (sort: TreeSort, rs: Runs(m, t)): StampedList(t) =
    case+ rs of
    | ~RunsNil() => StampedNil()
    | ~RunsCons(x, rest) => (
            case+ rest of
            | ~RunsNil() => x
            | ~RunsCons(y, more) =>
                collapse(sort, pass(sort, RunsCons(x, RunsCons(y, more)), RunsNil()))
        )

implement tree_order_entries(xs, sort) = collapse(sort, singles(xs, RunsNil()))
