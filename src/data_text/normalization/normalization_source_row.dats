#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_text/source/text_fields.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_source.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_row.sats"

(* The grown buffers are viewed indexed for one record: a single check that the
   record's words lie in the capacity, then the accesses are proven. A record
   outside the capacity is refused (false) and the draft is rejected. *)
fun set_word{c:nat}(maps: !BufN(c), at: int, cp: int): bool = let
    val k = airlock_int(at)
in
    if k >= 0 then (
        if bufn_capacity(maps) >= 4 * k + 4 then let
            val () = bufn_set32(maps, k, cp)
        in
            true
        end else
            false
    ) else
        false
end

fun store_word(maps: &Buf >> _, at: int, cp: int): bool = let
    val () = buf_index_var(maps)
    val ok = set_word(maps, at, cp)
    val () = buf_unindex_var(maps)
in
    ok
end

(* A missing previous row yields the maximal scalar so the new row is refused. *)
fun previous_scalar{c:nat}(rows: !BufN(c), previous: int): int = let
    val k = airlock_int(previous)
in
    if k >= 0 then (
        if bufn_capacity(rows) >= 36 * k + 36 then
            bufn_get32(rows, 9 * k)
        else
            2147483647
    ) else
        2147483647
end

fun write_row_at{c:nat}(rows: !BufN(c), at: int, row: NormalizationRow): bool = let
    val k = airlock_int(at)
in
    if k >= 0 then (
        if bufn_capacity(rows) >= 36 * k + 36 then let
            val () = normalization_row_write(rows, 9 * k, row)
        in
            true
        end else
            false
    ) else
        false
end

fun previous_cp(rows: &Buf >> _, count: int): int = let
    val () = buf_index_var(rows)
    val cp = previous_scalar(rows, isub(count, 1))
    val () = buf_unindex_var(rows)
in
    cp
end

fun put_row(rows: &Buf >> _, at: int, row: NormalizationRow): bool = let
    val () = buf_index_var(rows)
    val ok = write_row_at(rows, at, row)
    val () = buf_unindex_var(rows)
in
    ok
end

(* Space-separated scalars in [p, len): the remaining span len - p is the measure. *)
fun mapping_values{len,p:nat | p <= len} .<len-p>. (
    len: int(len),
    source: !Buf,
    p: int(p),
    maps: &Buf >> _,
    count: int
): int =
    if p >= len then
        count
    else let
        val parsed = text_hex_span(source, p, len)
        val cp = parsed.0
        val next = parsed.1
    in
        if not(normalization_scalar_valid(cp)) then
            ~1
        else if next <= p then
            ~1
        else let
            val () = buf_ensure(maps, imul(iadd(count, 1), 4))
        in
            if not(store_word(maps, count, cp)) then
                ~1
            else
                mapping_values(len, source, text_skip_span(source, next, len), maps, iadd(count, 1))
        end
    end

fun mapping_values_from(
    source: !Buf,
    start: int,
    finish: int,
    maps: &Buf >> _,
    count: int
): int = let
    val len = airlock_int(finish)
    val p = airlock_int(start)
in
    if p < 0 then
        ~1
    else if p <= len then
        mapping_values(len, source, p, maps, count)
    else
        count
end

fun store_row(
    rows: &Buf >> _,
    row: NormalizationRow,
    counts: DraftCounts,
    total: int
): DraftCounts =
    if ieq(row.ccc, 0) andalso not(normalization_has_mapping(row.kind)) then
        @{rows = counts.rows, mappings = total, valid = true}
    else let
        val previous =
            if ieq(counts.rows, 0) then
                ~1
            else
                previous_cp(rows, counts.rows)
        val valid =
            normalization_scalar_valid(row.cp)
                andalso igt(row.cp, previous)
                andalso not(normalization_hangul_syllable(row.cp))
    in
        if not(valid) then
            @{rows = counts.rows, mappings = total, valid = false}
        else let
            val at = counts.rows
            val () = buf_ensure(
                rows,
                imul(iadd(imul(at, NORMALIZATION_ROW_WORDS), NORMALIZATION_ROW_WORDS), 4)
            )
        in
            if put_row(rows, at, row) then
                @{rows = iadd(counts.rows, 1), mappings = total, valid = true}
            else
                @{rows = counts.rows, mappings = total, valid = false}
        end
    end

fun emit_mapping(
    source: !Buf,
    rows: &Buf >> _,
    maps: &Buf >> _,
    counts: DraftCounts,
    cp: int,
    ccc: int,
    start: int,
    finish: int
): DraftCounts = let
    val header = normalization_mapping_header(source, start, finish)
    val total =
        if header.valid then
            mapping_values_from(source, header.start, finish, maps, counts.mappings)
        else
            ~1
    val size = isub(total, counts.mappings)
    val valid =
        header.valid
            andalso ige(total, 0)
            andalso (not(normalization_has_mapping(header.kind)) orelse igt(size, 0))
    val row = @{
        cp = cp,
        ccc = ccc,
        kind = header.kind,
        offset = counts.mappings,
        count = size,
        depth = 0,
        canonical = (
            if normalization_has_mapping(header.kind) then
                0
            else
                1
        ),
        compatibility = (
            if normalization_has_mapping(header.kind) then
                0
            else
                1
        ),
        excluded = false
    }
in
    if not(valid) then
        @{rows = counts.rows, mappings = counts.mappings, valid = false}
    else
        store_row(rows, row, counts, total)
end

implement normalization_source_row(source, start, finish, rows, maps, counts) = let
    var position: int = start
    val cp = text_hex(source, position, finish)
    val cp_valid =
        igt(position, start)
            andalso ieq(buf_peek(source, position), CHAR_SEMICOLON)
            andalso ige(cp, 0)
            andalso ilt(cp, 1114112)
    val ccc_start = text_field(source, start, finish, 3)
    val ccc_end = text_find_byte(source, ccc_start, finish, 59)
    val () = position := ccc_start
    val ccc = text_decimal(source, position, ccc_end)
    val mapping_start = text_field(source, start, finish, 5)
    val mapping_end = text_find_byte(source, mapping_start, finish, 59)
    val valid =
        cp_valid
            andalso ige(ccc, 0)
            andalso ile(ccc, 255)
            andalso ieq(position, ccc_end)
            andalso ilt(mapping_end, finish)
in
    if not(valid) then
        @{rows = counts.rows, mappings = counts.mappings, valid = false}
    else
        emit_mapping(source, rows, maps, counts, cp, ccc, mapping_start, mapping_end)
end
