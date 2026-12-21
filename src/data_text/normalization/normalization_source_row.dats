#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "foundation/arith.sats"
staload "data_text/source/text_fields.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_source.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_row.sats"

(* Append one mapping word: the column grows to hold word m (4 * m + 4 bytes; 4 * m is within the
   old capacity, so the request fits an int), and the store is proven. *)
fn append_word(columns: !DraftColumns, cp: UnicodeScalar):<1> void =
    case+ columns of
    | @DraftColumns(rows, maps, n, m) => let
            val () = bufn_reserve(maps, 4 * m + 4)
            val () = bufn_set32(maps, m, cp)
            val () = m := m + 1
        in
            fold@(columns)
        end

(* The words appended so far. *)
fn mapping_total(columns: !DraftColumns):<> [m:nat | m <= SZ_MAX] int(m) =
    case+ columns of
    | @DraftColumns(rows, maps, n, m) => let
            val total = m
        in
            fold@(columns);
            total
        end

(* True iff cp follows the scalar of the last row (any cp follows no row). *)
fn after_last(columns: !DraftColumns, cp: UnicodeScalar):<> bool =
    case+ columns of
    | @DraftColumns(rows, maps, n, m) => let
            val ordered = (
                if n = 0 then
                    true
                else
                    cp > bufn_get32(rows, 9 * (n - 1))
            ): bool
        in
            fold@(columns);
            ordered
        end

(* Append one row: the column grows to hold row n (36 * n + 36 bytes). *)
fn append_row(columns: !DraftColumns, row: NormalizationRow):<1> void =
    case+ columns of
    | @DraftColumns(rows, maps, n, m) => let
            val () = bufn_reserve(rows, 36 * n + 36)
            val () = normalization_row_write(rows, 9 * n, row)
            val () = n := n + 1
        in
            fold@(columns)
        end

(* Space-separated scalars in [p, len): the remaining span len - p is the measure. False at a
   value that is no scalar or a field with no hex digit where a scalar belongs. *)
fun mapping_values{len,p:nat | p <= len} .<len-p>. (
    len: int(len),
    source: !Buf,
    p: int(p),
    columns: !DraftColumns
):<1> bool =
    if p >= len then
        true
    else let
        val @(cp, next) = text_hex_span(source, p, len)
    in
        if cp < 0 then
            false
        else if cp > UNICODE_MAX_SCALAR then
            false
        else if not(normalization_scalar_valid(cp)) then
            false
        else if next <= p then
            false
        else let
            val () = append_word(columns, cp)
        in
            mapping_values(len, source, text_skip_span(source, next, len), columns)
        end
    end

(* A row with no combining class and no mapping keeps nothing; any other row must follow the
   previous one in scalar order and lie outside the Hangul syllables (computed, never stored). *)
fn store_row(columns: !DraftColumns, row: NormalizationRow):<1> bool =
    if row.ccc = 0 andalso not(normalization_has_mapping(row.kind)) then
        true
    else if not(normalization_scalar_valid(row.cp)) then
        false
    else if not(after_last(columns, row.cp)) then
        false
    else if normalization_hangul_syllable(row.cp) then
        false
    else let
        val () = append_row(columns, row)
    in
        true
    end

(* A mapped row has at least one scalar; the mapping words are appended before the row is
   checked, as a rejected row ends the draft anyway. *)
fn emit_mapping{p,e:nat | p <= e}(
    source: !Buf,
    columns: !DraftColumns,
    cp: UnicodeScalar,
    ccc: NormCcc,
    start: int(p),
    finish: int(e)
):<1> bool = let
    val header = normalization_mapping_header(source, start, finish)
    val offset = mapping_total(columns)
in
    if not(header.valid) then
        false
    else if not(mapping_values(finish, source, header.start, columns)) then
        false
    else let
        val size = mapping_total(columns) - offset
        val unmapped = (
            if normalization_has_mapping(header.kind) then
                0
            else
                1
        ): [u:nat | u <= 1] int(u)
    in
        if size < 0 then
            false
        else if normalization_has_mapping(header.kind) andalso size = 0 then
            false
        else
            store_row(
                columns,
                @{
                    cp = cp,
                    ccc = ccc,
                    kind = header.kind,
                    offset = offset,
                    count = size,
                    depth = 0,
                    canonical = unmapped,
                    compatibility = unmapped,
                    excluded = false
                }
            )
    end
end

implement normalization_source_row(source, start, finish, columns) = let
    val @(cp, after_cp) = text_hex_span(source, start, finish)
    val ccc_start = text_field_span(source, start, finish, 3)
    val ccc_end = text_find_span(source, ccc_start, finish, 59)
    val @(ccc, after_ccc) = text_decimal_span(source, ccc_start, ccc_end)
    val mapping_start = text_field_span(source, start, finish, 5)
    val mapping_end = text_find_span(source, mapping_start, finish, 59)
in
    if after_cp <= start then
        false
    else if buf_peek(source, after_cp) != CHAR_SEMICOLON then
        false
    else if cp < 0 then
        false
    else if cp >= 1114112 then
        false
    else if ccc < 0 then
        false
    else if ccc > 255 then
        false
    else if after_ccc != ccc_end then
        false
    else if mapping_end >= finish then
        false
    else
        emit_mapping(source, columns, cp, ccc, mapping_start, mapping_end)
end
