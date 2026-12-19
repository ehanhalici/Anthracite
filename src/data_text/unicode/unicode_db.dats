#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
#include "foundation/sorted_search.hats"
staload "data_text/source/text_source.sats"
staload "data_text/unicode/unicode_db.sats"

implement grapheme_class_of(code) =
    case+ code of
    | 1 => GCR()
    | 2 => GLF()
    | 3 => GControl()
    | 4 => GExtend()
    | 5 => GZWJ()
    | 6 => GRegional()
    | 7 => GPrepend()
    | 8 => GSpacing()
    | 9 => GL()
    | 10 => GV()
    | 11 => GT()
    | 12 => GLV()
    | 13 => GLVT()
    | _ => GOther()

implement conjunct_class_of(code) =
    case+ code of
    | 1 => InConsonant()
    | 2 => InExtend()
    | 3 => InLinker()
    | _ => InNone()

(* The serialized table: a 12-byte header (magic, version, range count) and 12 bytes per range
   (first, last, packed). *)
macdef UNICODE_DB_MAGIC = 1096106837
macdef UNICODE_DB_VERSION = 180000
(* The most ranges a table of at most SZ_MAX bytes holds: (SZ_MAX - 12) / 12. *)
macdef UNICODE_DB_MAX_RANGES = 89478484

vtypedef Bounds(l:addr,n:int) = arrayptr(UnicodeBound, l, n)
vtypedef Packs(l:addr,n:int) = arrayptr(UnicodePacked, l, n)

fn bound_at{l:addr}{n,i:nat | i < n}(a: !Bounds(l, n), i: int(i)):<> UnicodeBound =
    arrayptr_get_at<UnicodeBound>(a, g1int2uint_int_size(i))

fn pack_at{l:addr}{n,i:nat | i < n}(a: !Packs(l, n), i: int(i)):<> UnicodePacked =
    arrayptr_get_at<UnicodePacked>(a, g1int2uint_int_size(i))

(* ---- loading: the file's words are read once, validated, and stored in typed columns ---- *)

(* Range r of the raw table: words 3+3r (first), 4+3r (last), 5+3r (packed); the length
   12 + 12n covers them. Each range must start where the previous one ended, keep first <= last
   <= UNICODE_MAX_SCALAR and a packed value 0..127 whose grapheme class is at most 13; the last
   range ends at UNICODE_MAX_SCALAR. *)
fun ranges_load
    {c,n:nat | c <= SZ_MAX; 12 + 12 * n <= c}
    {r:nat | r <= n}
    {e:nat | e <= UNICODE_MAX_SCALAR + 1}
    {ls,lf,lp:addr}
    .<n-r>.
(
    raw: !BufN(c),
    count: int(n),
    r: int(r),
    expected: int(e),
    starts: !Bounds(ls, n),
    finishes: !Bounds(lf, n),
    packs: !Packs(lp, n)
):<!wrt> bool =
    if r >= count then
        expected = UNICODE_MAX_SCALAR + 1
    else let
        val start = bufn_get32(raw, 3 + 3 * r)
        val finish = bufn_get32(raw, 4 + 3 * r)
        val packed = bufn_get32(raw, 5 + 3 * r)
    in
        if start != expected then
            false
        else if finish < start then
            false
        else if finish > UNICODE_MAX_SCALAR then
            false
        else if packed < 0 then
            false
        else if packed > 127 then
            false
        else if packed % 16 > 13 then
            false
        else let
            val () = arrayptr_set_at<UnicodeBound>(starts, g1int2uint_int_size(r), start)
            val () = arrayptr_set_at<UnicodeBound>(finishes, g1int2uint_int_size(r), finish)
            val () = arrayptr_set_at<UnicodePacked>(packs, g1int2uint_int_size(r), packed)
        in
            ranges_load(raw, count, r + 1, finish + 1, starts, finishes, packs)
        end
    end

(* Dense slots [s, last] (clipped to the dense array) take value. *)
fun dense_span{s:nat | s <= UNICODE_DENSE_SCALARS}{ld:addr} .<UNICODE_DENSE_SCALARS-s>. (
    dense: !Packs(ld, UNICODE_DENSE_SCALARS),
    s: int(s),
    last: UnicodeBound,
    value: UnicodePacked
):<!wrt> void =
    if s >= UNICODE_DENSE_SCALARS then
        ()
    else if s <= last then let
        val () = arrayptr_set_at<UnicodePacked>(dense, g1int2uint_int_size(s), value)
    in
        dense_span(dense, s + 1, last, value)
    end else
        ()

(* The ranges are contiguous from 0 and sorted, so every dense slot gets written and the first
   range starting past the dense array ends the fill. *)
fun dense_fill{n:nat | n <= SZ_MAX}{r:nat | r <= n}{ls,lf,lp,ld:addr} .<n-r>. (
    starts: !Bounds(ls, n),
    finishes: !Bounds(lf, n),
    packs: !Packs(lp, n),
    dense: !Packs(ld, UNICODE_DENSE_SCALARS),
    count: int(n),
    r: int(r)
):<!wrt> void =
    if r >= count then
        ()
    else let
        val first = bound_at(starts, r)
    in
        if first >= UNICODE_DENSE_SCALARS then
            ()
        else let
            val () = dense_span(dense, first, bound_at(finishes, r), pack_at(packs, r))
        in
            dense_fill(starts, finishes, packs, dense, count, r + 1)
        end
    end

fn columns_free{n:nat}{ls,lf,lp:addr}(
    starts: Bounds(ls, n),
    finishes: Bounds(lf, n),
    packs: Packs(lp, n),
    count: int(n)
):<1> void = let
    val () = mem_array_free<UnicodeBound>(starts, g1int2uint_int_size(count))
    val () = mem_array_free<UnicodeBound>(finishes, g1int2uint_int_size(count))
in
    mem_array_free<UnicodePacked>(packs, g1int2uint_int_size(count))
end

fn database{c,n:nat | c <= SZ_MAX; 12 + 12 * n <= c; 0 < n}(
    raw: !BufN(c),
    count: int(n)
):<1> UnicodeLoad = let
    val size = g1int2uint_int_size(count)
    val starts = mem_array_make_elt<UnicodeBound>(size, 0)
    val finishes = mem_array_make_elt<UnicodeBound>(size, 0)
    val packs = mem_array_make_elt<UnicodePacked>(size, 0)
in
    if ranges_load(raw, count, 0, 0, starts, finishes, packs) then let
        val dense = mem_array_make_elt<UnicodePacked>(g1int2uint_int_size(UNICODE_DENSE_SCALARS), 0)
        val () = dense_fill(starts, finishes, packs, dense, count, 0)
    in
        UnicodeLoaded(UnicodeDb(starts, finishes, packs, dense, count))
    end else let
        val () = columns_free(starts, finishes, packs, count)
    in
        UnicodeDataError()
    end
end

(* The header: the magic, the version, a positive range count, and a length of exactly the
   header and the ranges. *)
fn parsed{c,m:nat | c <= SZ_MAX; m <= c}(raw: !BufN(c), length: int(m)):<1> UnicodeLoad =
    if length < 12 then
        UnicodeDataError()
    else let
        val count = bufn_get32(raw, 2)
    in
        if bufn_get32(raw, 0) != UNICODE_DB_MAGIC then
            UnicodeDataError()
        else if bufn_get32(raw, 1) != UNICODE_DB_VERSION then
            UnicodeDataError()
        else if count <= 0 then
            UnicodeDataError()
        else if count > UNICODE_DB_MAX_RANGES then
            UnicodeDataError()
        else if 12 + 12 * count != length then
            UnicodeDataError()
        else
            database(raw, count)
    end

fn accept_database(b: Buf):<1> UnicodeLoad = let
    val raw = buf_index_open(b)
    val result = parsed(raw, bufn_len(raw))
    val () = bufn_free(raw)
in
    result
end

implement unicode_load(input) =
    case+ input of
    | ~TextFile(b) => accept_database(b)
    | ~TextFileError(code) => UnicodeDataError()

(* ---- lookup ---- *)

(* The properties of the range holding cp, 0 when none does: the ranges are sorted by scalar. *)
fn lookup{n:nat | n <= SZ_MAX}{ls,lf,lp:addr}(
    starts: !Bounds(ls, n),
    finishes: !Bounds(lf, n),
    packs: !Packs(lp, n),
    cp: int,
    count: int(n)
):<1> UnicodePacked = let
    stadef fit = lam (k: int) => ROWS_HELD(k, n)

    implement bsearch_rows$order<Bounds(ls,n),Bounds(lf,n)><fit> {m,i}(
        pf | starts,
        finishes,
        i,
        x
    ) = let
        prval ROWS_HELD() = pf
    in
        sorted_order_span(x, bound_at(starts, i), bound_at(finishes, i))
    end

    val row = bsearch_rows<Bounds(ls,n),Bounds(lf,n)><fit> {n}(
        ROWS_HELD() | starts,
        finishes,
        cp,
        0,
        count
    )
in
    if row >= 0 then pack_at(packs, row) else 0
end

(* The one lift of a scalar from outside the module (the callers hold plain ints): it only
   selects the dense slot, every bound below is the comparison that follows it. *)
fn properties(db: !UnicodeDb, cp: int):<1> UnicodePacked = let
    val+ UnicodeDb(starts, finishes, packs, dense, count) = db
    val s = airlock_int(cp)
in
    if s < 0 then
        lookup(starts, finishes, packs, cp, count)
    else if s < UNICODE_DENSE_SCALARS then
        pack_at(dense, s)
    else
        lookup(starts, finishes, packs, cp, count)
end

fun dense_match{s:nat | s <= UNICODE_DENSE_SCALARS} .<UNICODE_DENSE_SCALARS-s>. (
    db: !UnicodeDb,
    scalar: int(s)
):<1> bool =
    if scalar < UNICODE_DENSE_SCALARS then let
        val+ UnicodeDb(starts, finishes, packs, dense, count) = db
    in
        pack_at(dense, scalar) = lookup(starts, finishes, packs, scalar, count)
            andalso dense_match(db, scalar + 1)
    end else
        true

implement unicode_properties_dense_match(db) = dense_match(db, 0)

implement unicode_grapheme(db, cp) = grapheme_class_of(properties(db, cp) % 16)

implement unicode_conjunct(db, cp) = conjunct_class_of(properties(db, cp) / 16 % 4)

implement unicode_pictographic(db, cp) = properties(db, cp) >= 64

implement unicode_dispose(db) = let
    val+ ~UnicodeDb(starts, finishes, packs, dense, count) = db
    val () = columns_free(starts, finishes, packs, count)
in
    mem_array_free<UnicodePacked>(dense, g1int2uint_int_size(UNICODE_DENSE_SCALARS))
end
