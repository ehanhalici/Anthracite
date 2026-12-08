#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "search/literal/literal_search.sats"
staload "search/literal/literal_work.sats"

(* The proven negation of the literal: a plain ~1 compiles to a checked operation. *)
macdef NO_SCALAR = arith_neg(1)

fun scalar_valid(cp: int): bool =
    cp >= 0
        andalso cp <= UNICODE_MAX_SCALAR
        andalso not(cp >= UNICODE_SURROGATE_START andalso cp < UNICODE_SURROGATE_LIMIT)

(* Entry i < e occupies words 3+2i and 4+2i; 4*(3+2e) <= t proves both. The
   entries were checked at load (scalar_valid), so a negative word never gets
   here; the logged fallback keeps the lookup total and returns the scalar. *)
fun folded_word{t,e,i,c:nat | c <= I32_MAX; 4 * (3 + 2 * e) <= t; t <= SZ_MAX; i < e}(
    table: !BufN(t),
    count: int(e),
    i: int(i),
    cp: int(c)
): [r:nat | r <= I32_MAX] int(r) = let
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

(* Binary search over the entries [low, high): the width high - low is the measure; the
   middle lies inside it, so the entry read is proven and the width shrinks on both sides. *)
fun search
    {t,e,c,lo,hi:nat | c <= I32_MAX; 4 * (3 + 2 * e) <= t; t <= SZ_MAX; lo <= hi; hi <= e}
    .<hi-lo>.
(
    table: !BufN(t),
    count: int(e),
    cp: int(c),
    low: int(lo),
    high: int(hi)
): [r:nat | r <= I32_MAX] int(r) =
    if low >= high then
        cp
    else let
        val middle = low + (high - low) / 2
        val value = bufn_get32(table, 3 + 2 * middle)
    in
        if value = cp then
            folded_word(table, count, middle, cp)
        else if cp < value then
            search(table, count, cp, low, middle)
        else
            search(table, count, cp, middle + 1, high)
    end

implement literal_case_lookup(table, count, cp) = search(table, count, cp, 0, count)

fun entries{t,e,i:nat | 4 * (3 + 2 * e) <= t; t <= SZ_MAX; i <= e} .<e-i>. (
    table: !BufN(t),
    count: int(e),
    i: int(i),
    previous: int
): bool =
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
fun table_sound{t,e:nat | 4 * (3 + 2 * e) <= t; t <= SZ_MAX}(table: !BufN(t), count: int(e)): bool =
    bufn_get32(table, SEARCH_CASE_HEADER_MAGIC) = SEARCH_CASE_MAGIC
        andalso bufn_get32(table, SEARCH_CASE_HEADER_VERSION) = SEARCH_CASE_VERSION
        andalso entries(table, count, 0, NO_SCALAR)

fun table_reject{t:nat}(table: BufN(t)): Option_vt(LiteralTable) = let
    val () = println!("event=literal_case_open status=rejected reason=invalid_table")
    val () = bufn_free(table)
in
    None_vt()
end

(* The length of the bytes holds the header, the remaining bytes are whole entries, and the
   count word names exactly them: 12 + 8 * count is the length, which lies inside the
   capacity (bufn_len), so no entry read leaves the table. *)
fun table_counted{t,m:nat | m <= t; t <= SZ_MAX}(
    table: BufN(t),
    bytes: int(m)
): Option_vt(LiteralTable) =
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
