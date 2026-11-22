#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "search/literal/literal_search.sats"
staload "search/literal/literal_work.sats"
fun scalar_valid(cp: int): bool = ige(cp,0) andalso ile(cp,UNICODE_MAX_SCALAR)
  andalso not(ige(cp,UNICODE_SURROGATE_START) andalso ilt(cp,UNICODE_SURROGATE_LIMIT))
(* Entry i < e occupies words 3+2i and 4+2i; 4*(3+2e) <= t proves both. *)
fun search{t,e,n:nat | 4*(3+2*e) <= t} .<n>. (fuel: int(n),table: !BufN(t),count: int(e),cp: int,low: natLte(e),high: natLte(e)): int =
  if low >= high then cp else if fuel = 0 then cp else let
    val middle = airlock_int(iadd(low,idiv(isub(high,low),2)))
  in if middle < 0 then cp else if middle >= count then cp else let
    val value = bufn_get32(table,3 + 2*middle)
  in if ieq(value,cp) then bufn_get32(table,4 + 2*middle)
    else if ilt(cp,value) then search(fuel-1,table,count,cp,low,middle)
    else search(fuel-1,table,count,cp,middle + 1,high) end end
implement literal_case_lookup(table,count,cp) = search(SEARCH_CASE_LOOKUP_BITS,table,count,cp,0,count)
fun entries{t,e,i:nat | 4*(3+2*e) <= t; i <= e} .<e-i>. (table: !BufN(t),count: int(e),i: int(i),previous: int): bool =
  if i >= count then true else let
    val cp = bufn_get32(table,3 + 2*i)
    val folded = bufn_get32(table,4 + 2*i)
  in igt(cp,previous) andalso scalar_valid(cp) andalso scalar_valid(folded)
    andalso ieq(literal_case_lookup(table,count,folded),folded) andalso entries(table,count,i+1,cp) end
fun table_sound{t,e:nat | 4*(3+2*e) <= t}(table: !BufN(t),count: int(e),bytes: int): bool = let
  val header = imul(SEARCH_CASE_HEADER_WORDS,WORD32_BYTES)
  val record = imul(SEARCH_CASE_ENTRY_WORDS,WORD32_BYTES)
in ige(bytes,header) andalso ieq(bufn_get32(table,SEARCH_CASE_HEADER_MAGIC),SEARCH_CASE_MAGIC)
  andalso ieq(bufn_get32(table,SEARCH_CASE_HEADER_VERSION),SEARCH_CASE_VERSION)
  andalso ieq(imod(isub(bytes,header),record),0) andalso ieq(count,idiv(isub(bytes,header),record))
  andalso entries(table,count,0,~1) end
fun table_reject{t:nat}(table: BufN(t)): Option_vt(LiteralTable) = let val () = bufn_free(table) in None_vt() end
(* The header words are read once the capacity covers them; the count is the
   only untrusted size and is checked against the capacity before any entry. *)
fun table_loaded{t:nat}(table: BufN(t),bytes: int): Option_vt(LiteralTable) =
  if bufn_capacity(table) >= 12 then let
    val count = airlock_int(bufn_get32(table,SEARCH_CASE_HEADER_COUNT))
  in if count >= 0 then (
      if 12 + 8*count <= bufn_capacity(table) then (
        if table_sound(table,count,bytes) then Some_vt(LiteralTable(table,count)) else table_reject(table))
      else table_reject(table))
    else table_reject(table) end
  else table_reject(table)
implement literal_case_open(raw) = let val bytes = buf_len(raw)
in table_loaded(buf_index_open(raw),bytes) end
