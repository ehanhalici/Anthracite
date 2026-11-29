#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/nat_ix.hats"
staload "mem.sats"
staload "airlock.sats"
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

(* Range r of n: words 3+3r (start), 4+3r (finish), 5+3r (packed). *)
fun range_word{c,n:nat | 12 + 12 * n <= c}{r:nat | r < n}{f:nat | f < 3}(
    b: !BufN(c),
    count: int(n),
    r: int(r),
    field: int(f)
): int = bufn_get32(b, 3 + 3 * r + field)

fun ranges_valid{c,n:nat | 12 + 12 * n <= c}{r:nat | r <= n} .<n-r>. (
    b: !BufN(c),
    count: int(n),
    r: int(r),
    expected: int
): bool =
    if r >= count then
        ieq(expected, UNICODE_MAX_SCALAR + 1)
    else let
        val start = range_word(b, count, r, 0)
        val finish = range_word(b, count, r, 1)
        val packed = range_word(b, count, r, 2)
    in
        if ine(start, expected)
            orelse ilt(finish, start)
            orelse igt(finish, UNICODE_MAX_SCALAR)
            orelse ilt(packed, 0)
            orelse igt(packed, 127)
            orelse igt(imod(packed, 16), 13)
        then
            false
        else
            ranges_valid(b, count, r + 1, iadd(finish, 1))
    end

fun dense_span
    {c,n:nat | 12 + 12 * n + 4 * UNICODE_DENSE_SCALARS <= c}
    {s:nat | s <= UNICODE_DENSE_SCALARS}
    .<UNICODE_DENSE_SCALARS-s>.
(b: !BufN(c), count: int(n), s: int(s), last: int, value: int): void =
    if s < UNICODE_DENSE_SCALARS then (
        if s <= last then let
            val () = bufn_set32(b, 3 + 3 * count + s, value)
        in
            dense_span(b, count, s + 1, last, value)
        end else
            ()
    ) else
        ()

(* Called after validation: ranges are contiguous from 0, so all slots are written. *)
fun dense_fill{c,n:nat | 12 + 12 * n + 4 * UNICODE_DENSE_SCALARS <= c}{r:nat | r <= n} .<n-r>. (
    b: !BufN(c),
    count: int(n),
    r: int(r)
): void =
    if r >= count then
        ()
    else let
        val first = airlock_int(range_word(b, count, r, 0))
    in
        if first < 0 then
            ()
        else if first >= UNICODE_DENSE_SCALARS then
            ()
        else let
            val () =
                dense_span(b, count, first, range_word(b, count, r, 1), range_word(b, count, r, 2))
        in
            dense_fill(b, count, r + 1)
        end
    end

fun grown{n:nat}(b0: Buf, count: int(n)): Buf = let
    var b: Buf = b0
    val bytes = (3 + 3 * count + UNICODE_DENSE_SCALARS) * WORD32_BYTES
    val () = buf_extend(b, bytes)
in
    b
end

fun rejected(b: Buf): UnicodeLoad = let
    val () = buf_free(b)
in
    UnicodeDataError()
end

fun indexed{c,n:nat}(table: BufN(c), count: int(n)): UnicodeLoad =
    if bufn_capacity(table) >= 12 + 12 * count + 4 * UNICODE_DENSE_SCALARS then (
        if ranges_valid(table, count, 0, 0) then let
            val () = dense_fill(table, count, 0)
        in
            UnicodeLoaded(UnicodeDb(table, count))
        end else
            rejected(buf_index_close(table))
    ) else
        rejected(buf_index_close(table))

(* The raw file is indexed first: words 0..2 are proven readable once the
   capacity covers the 12-byte header. *)
fun header_count{c:nat}(b: !BufN(c)): int =
    if bufn_capacity(b) < 12 then
        0
    else
        bufn_get32(b, 2)

fun header_ok{c:nat}(b: !BufN(c)): bool =
    if bufn_capacity(b) < 12 then
        false
    else let
        val length = bufn_len(b)
        val count = bufn_get32(b, 2)
    in
        ige(length, 12)
            andalso ieq(bufn_get32(b, 0), 1096106837)
            andalso ieq(bufn_get32(b, 1), 180000)
            andalso igt(count, 0)
    end

fun accept_database(b: Buf): UnicodeLoad = let
    val [c0:int] raw = buf_index_open(b)
    val length = bufn_len(raw)
    val count = header_count(raw)
    val size_ok =
        header_ok(raw)
            andalso ieq(imod(isub(length, 12), 12), 0)
            andalso ieq(count, idiv(isub(length, 12), 12))
    val b = buf_index_close(raw)
in
    if size_ok then (
        case+ nat_ix(count) of
        | ~Some_vt(n) => let
                val [c:int] table = buf_index_open(grown(b, n))
            in
                indexed(table, n)
            end
        | ~None_vt() => let
                val () = println!("event=unicode_db status=rejected reason=negative_range_count")
            in
                rejected(b)
            end
    ) else
        rejected(b)
end

implement unicode_load(input) =
    case+ input of
    | ~TextFile(b) => accept_database(b)
    | ~TextFileError(code) => UnicodeDataError()

fun lookup{c,n:nat | 12 + 12 * n <= c}{lo,hi:nat | lo <= hi; hi <= n} .<hi-lo>. (
    b: !BufN(c),
    count: int(n),
    cp: int,
    lo: int(lo),
    hi: int(hi)
): int =
    if lo >= hi then
        0
    else let
        val mid = lo + (hi - lo) / 2
    in
        let
            val start = range_word(b, count, mid, 0)
            val finish = range_word(b, count, mid, 1)
        in
            if ilt(cp, start) then
                lookup(b, count, cp, lo, mid)
            else if igt(cp, finish) then
                lookup(b, count, cp, mid + 1, hi)
            else
                range_word(b, count, mid, 2)
        end
    end

fun dense_value
    {c,n:nat | 12 + 12 * n + 4 * UNICODE_DENSE_SCALARS <= c}
    {s:nat | s < UNICODE_DENSE_SCALARS}
(b: !BufN(c), count: int(n), scalar: int(s)): int = bufn_get32(b, 3 + 3 * count + scalar)

fun properties(db: !UnicodeDb, cp: int): int = let
    val+ UnicodeDb(b, count) = db
    val s = airlock_int(cp)
in
    if s >= 0 then (
        if s < UNICODE_DENSE_SCALARS then
            dense_value(b, count, s)
        else
            lookup(b, count, cp, 0, count)
    ) else
        lookup(b, count, cp, 0, count)
end

fun dense_match
    {c,n:nat | 12 + 12 * n + 4 * UNICODE_DENSE_SCALARS <= c}
    {s:nat | s <= UNICODE_DENSE_SCALARS}
    .<UNICODE_DENSE_SCALARS-s>.
(b: !BufN(c), count: int(n), scalar: int(s)): bool =
    if scalar < UNICODE_DENSE_SCALARS then
        ieq(dense_value(b, count, scalar), lookup(b, count, scalar, 0, count))
            andalso dense_match(b, count, scalar + 1)
    else
        true

implement unicode_properties_dense_match(db) = let
    val+ UnicodeDb(b, count) = db
in
    dense_match(b, count, 0)
end

implement unicode_grapheme(db, cp) = grapheme_class_of(imod(properties(db, cp), 16))

implement unicode_conjunct(db, cp) = conjunct_class_of(imod(idiv(properties(db, cp), 16), 4))

implement unicode_pictographic(db, cp) = ige(properties(db, cp), 64)

implement unicode_dispose(db) = let
    val+ ~UnicodeDb(b, count) = db
in
    bufn_free(b)
end
