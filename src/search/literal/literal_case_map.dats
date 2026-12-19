#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/sorted_search.hats"
staload "search/literal/literal_search.sats"
staload "search/literal/literal_work.sats"

(* The proven negation of the literal: a plain ~1 compiles to a checked operation. *)
macdef NO_SCALAR = arith_neg(1)

fn scalar_valid(cp: int):<> bool =
    cp >= 0
        andalso cp <= UNICODE_MAX_SCALAR
        andalso not(cp >= UNICODE_SURROGATE_START andalso cp < UNICODE_SURROGATE_LIMIT)

(* Entry i < e occupies words 3+2i and 4+2i; 4*(3+2e) <= t proves both. The
   entries were checked at load (scalar_valid), so a negative word never gets
   here; the logged fallback keeps the lookup total and returns the scalar. *)
fn folded_word{t,e,i,c:nat | c <= I32_MAX; 4 * (3 + 2 * e) <= t; t <= SZ_MAX; i < e}(
    table: !BufN(t),
    count: int(e),
    i: int(i),
    cp: int(c)
):<1> [r:nat | r <= I32_MAX] int(r) = let
    val w = bufn_get32(table, 4 + 2 * i)
in
    if w >= 0 then
        w
    else let
        val () =
            println!("event=literal_case_lookup status=rejected reason=negative_entry value=", w)
    in
        cp
    end
end

(* The entries are sorted by scalar (word 3 + 2i of entry i): the folded scalar of cp's entry, cp
   itself when it has none. *)
implement literal_case_lookup{t,e,c}(table, count, cp) = let
    stadef fit = lam (k: int) => ROWS_HELD(4 * (3 + 2 * k), t)

    implement bsearch_rows$order<BufN(t),int(e)><fit> {m,i}(pf | table, held, i, x) = let
        prval ROWS_HELD() = pf
    in
        sorted_order_key(x, bufn_get32(table, 3 + 2 * i))
    end

    val entry = bsearch_rows<BufN(t),int(e)><fit> {e}(ROWS_HELD() | table, count, cp, 0, count)
in
    if entry >= 0 then
        folded_word(table, count, entry, cp)
    else
        cp
end

fun entries{t,e,i:nat | 4 * (3 + 2 * e) <= t; t <= SZ_MAX; i <= e} .<e-i>. (
    table: !BufN(t),
    count: int(e),
    i: int(i),
    previous: int
):<1> bool =
    if i >= count then
        true
    else let
        val cp = bufn_get32(table, 3 + 2 * i)
        val folded = bufn_get32(table, 4 + 2 * i)
    in
        if cp < 0 then
            false
        else if folded < 0 then
            false
        else
            cp > previous
                andalso scalar_valid(cp)
                andalso scalar_valid(folded)
                andalso literal_case_lookup(table, count, folded) = folded
                andalso entries(table, count, i + 1, cp)
    end

(* The header words and the entries of a table whose length covers exactly its count. *)
fn table_sound{t,e:nat | 4 * (3 + 2 * e) <= t; t <= SZ_MAX}(
    table: !BufN(t),
    count: int(e)
):<1> bool =
    bufn_get32(table, SEARCH_CASE_HEADER_MAGIC) = SEARCH_CASE_MAGIC
        andalso bufn_get32(table, SEARCH_CASE_HEADER_VERSION) = SEARCH_CASE_VERSION
        andalso entries(table, count, 0, NO_SCALAR)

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
        else if table_sound(table, count) then
            Some_vt(LiteralTable(table, count))
        else
            table_reject(table)
    end

implement literal_case_open(raw) = let
    val table = buf_index_open(raw)
    val bytes = bufn_len(table)
in
    table_counted(table, bytes)
end
