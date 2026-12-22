#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/sorted_search.hats"
#include "mem_array.hats"
staload "data_text/unicode/unicode_scalar.sats"
staload "search/literal/literal_search.sats"
staload "search/literal/literal_work.sats"

(* The proven negation of the literal: a plain ~1 compiles to a checked operation. *)
macdef NO_SCALAR = arith_neg(1)

fn is_surrogate(cp: UnicodeScalar):<> bool =
    cp >= UNICODE_SURROGATE_START andalso cp < UNICODE_SURROGATE_LIMIT

(* The entries are sorted by scalar: the folded scalar of cp's entry, cp itself when it has none. *)
implement literal_case_lookup{l}{e}(rows, count, cp) = let
    stadef fit = lam (k: int) => ROWS_HELD(k, e)

    implement bsearch_rows$order<arrayptr(CaseRow,l,e),int(e)><fit> {m,i}(
        pf | table,
        held,
        i,
        x
    ) = let
        prval ROWS_HELD() = pf
        val row = arrayptr_get_at_gint<CaseRow>(table, i)
    in
        sorted_order_key(x, row.scalar)
    end

    val entry =
        bsearch_rows<arrayptr(CaseRow,l,e),int(e)><fit> {e}(ROWS_HELD() | rows, count, cp, 0, count)
in
    if entry >= 0 then let
        val row = arrayptr_get_at_gint<CaseRow>(rows, entry)
    in
        row.folded
    end else
        cp
end

(* Entries i.. of the file (words 3 + 2i and 4 + 2i, inside the capacity by 4 * (3 + 2e) <= t)
   read into the table: both words are scalars, and the scalars ascend. *)
fun entries_read{l:addr}{t,e,i:nat | 4 * (3 + 2 * e) <= t; t <= SZ_MAX; i <= e} .<e-i>. (
    table: !BufN(t),
    rows: !arrayptr(CaseRow, l, e),
    count: int(e),
    i: int(i),
    previous: UnicodeScalarRead
):<1> bool =
    if i >= count then
        true
    else let
        val cp = bufn_get32(table, 3 + 2 * i)
        val folded = bufn_get32(table, 4 + 2 * i)
    in
        if cp <= previous then
            false
        else if cp > UNICODE_MAX_SCALAR then
            false
        else if folded < 0 then
            false
        else if folded > UNICODE_MAX_SCALAR then
            false
        else if is_surrogate(cp) then
            false
        else if is_surrogate(folded) then
            false
        else let
            val () = arrayptr_set_at_gint<CaseRow>(rows, i, @{scalar = cp, folded = folded})
        in
            entries_read(table, rows, count, i + 1, cp)
        end
    end

(* A folded scalar folds to itself. *)
fun entries_settled{l:addr}{e,i:nat | i <= e; e <= SZ_MAX} .<e-i>. (
    rows: !arrayptr(CaseRow, l, e),
    count: int(e),
    i: int(i)
):<1> bool =
    if i >= count then
        true
    else let
        val row = arrayptr_get_at_gint<CaseRow>(rows, i)
        val folded = row.folded
    in
        if literal_case_lookup(rows, count, folded) = folded then
            entries_settled(rows, count, i + 1)
        else
            false
    end

(* The header words and the entries of a file whose length covers exactly its count. *)
fn table_sound{l:addr}{t,e:nat | 4 * (3 + 2 * e) <= t; t <= SZ_MAX}(
    table: !BufN(t),
    rows: !arrayptr(CaseRow, l, e),
    count: int(e)
):<1> bool =
    if bufn_get32(table, SEARCH_CASE_HEADER_MAGIC) != SEARCH_CASE_MAGIC then
        false
    else if bufn_get32(table, SEARCH_CASE_HEADER_VERSION) != SEARCH_CASE_VERSION then
        false
    else if entries_read(table, rows, count, 0, NO_SCALAR) then
        entries_settled(rows, count, 0)
    else
        false

implement literal_case_free(table) = let
    val+ ~LiteralTable(rows, count) = table
in
    mem_array_free<CaseRow>(rows, i2sz(count))
end

fn table_reject{t:nat}(table: BufN(t)):<1> Option_vt(LiteralTable) = let
    val () = println!("event=literal_case_open status=rejected reason=invalid_table")
    val () = bufn_free(table)
in
    None_vt()
end

(* The length of the bytes holds the header, the remaining bytes are whole entries, and the
   count word names exactly them: 12 + 8 * count is the length, which lies inside the
   capacity (bufn_len), so no entry read leaves the table. *)
fn table_counted{t,m:nat | m <= t; t <= SZ_MAX}(
    table: BufN(t),
    bytes: int(m)
):<1> Option_vt(LiteralTable) =
    if bytes < SEARCH_CASE_HEADER_WORDS * WORD32_BYTES then
        table_reject(table)
    else let
        val body = bytes - SEARCH_CASE_HEADER_WORDS * WORD32_BYTES
        val count = body / (SEARCH_CASE_ENTRY_WORDS * WORD32_BYTES)
    in
        if body % (SEARCH_CASE_ENTRY_WORDS * WORD32_BYTES) != 0 then
            table_reject(table)
        else if bufn_get32(table, SEARCH_CASE_HEADER_COUNT) != count then
            table_reject(table)
        else let
            val rows = mem_array_make_elt<CaseRow>(i2sz(count), @{scalar = 0, folded = 0})
            val sound = table_sound(table, rows, count)
        in
            if sound then let
                val () = bufn_free(table)
            in
                Some_vt(LiteralTable(rows, count))
            end else let
                val () = mem_array_free<CaseRow>(rows, i2sz(count))
            in
                table_reject(table)
            end
        end
    end

implement literal_case_open(raw) = let
    val table = buf_index_open(raw)
    val bytes = bufn_len(table)
in
    table_counted(table, bytes)
end
