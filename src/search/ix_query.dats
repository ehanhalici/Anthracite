#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef IX_QUERY_PARSE_OMAP_INITIAL_BYTES = 64


staload "mem.sats"
staload "os/fs.sats"
staload "airlock.sats"
staload "search/ix_fold.sats"
staload "search/ix_query.sats"

implement qop_code(qop) = case+ qop of
  | QPlain() => 0
  | QTag() => 1
  | QWiki() => 2
  | QHeading() => 3
  | QFile() => 4
  | QTask() => 5
  | QCode() => 6

implement qop_of(code) =
  if code = 1 then QTag()
  else if code = 2 then QWiki()
  else if code = 3 then QHeading()
  else if code = 4 then QFile()
  else if code = 5 then QTask()
  else if code = 6 then QCode()
  else QPlain()

#include "search/private/ix_words/ix_push32.hats"

#include "search/private/ix_query/skip_whitespace.hats"

fun scan_quote{c,n,p:nat | p <= n; n <= c} .<n-p>. (q: !BufN(c), n: int(n), p: int(p)): [r:int | p <= r; r <= n] int(r) =
  if p < n then (if ine(bufn_get(q, p), CHAR_QUOTE) then scan_quote(q, n, p + 1) else p) else p

fun scan_word{c,n,p:nat | p <= n; n <= c} .<n-p>. (q: !BufN(c), n: int(n), p: int(p)): [r:int | p <= r; r <= n] int(r) =
  if p < n then (if igt(bufn_get(q, p), CHAR_SPACE) then scan_word(q, n, p + 1) else p) else p

fun matches_ascii_tail{c,p,s,i:nat | p + s <= c; i <= s} .<s-i>. (
  q: !BufN(c), p: int(p), s: int(s), i: int(i), text: string
): bool =
  if i < s then ieq(bufn_get(q, p + i), c_str_byte(text, i)) andalso matches_ascii_tail(q, p, s, i + 1, text)
  else true

(* position and the text length are lifted once; the guards prove position +
   size <= limit <= capacity before any byte is read. *)
fun matches_ascii{c:nat}(q: !BufN(c), position: int, limit: int, text: string): bool = let
  val p = airlock_int(position)
  val l = airlock_int(limit)
  val s = airlock_int(c_strlen(text))
in
  if p >= 0 then (
    if s >= 0 then (
      if p + s <= l then (if l <= bufn_capacity(q) then matches_ascii_tail(q, p, s, 0, text) else false)
      else false
    ) else false
  ) else false
end

fun detect_query_operator{c:nat}(q: !BufN(c), p: int, n: int, skip: &int >> _): QOp =
  if matches_ascii(q,p,n,"#") then (skip := c_strlen("#"); QTag())
  else if matches_ascii(q,p,n,"[[") then (skip := c_strlen("[["); QWiki())
  else if matches_ascii(q,p,n,"h:") then (skip := c_strlen("h:"); QHeading())
  else if matches_ascii(q,p,n,"file:") then (skip := c_strlen("file:"); QFile())
  else if matches_ascii(q,p,n,"task:") then (skip := c_strlen("task:"); QTask())
  else if matches_ascii(q,p,n,"code:") then (skip := c_strlen("code:"); QCode())
  else (skip := 0; QPlain())

fun task_status_code{c:nat}(pool: !BufN(c),offset: int,size: int): int =
  if ieq(size,c_strlen("todo")) andalso matches_ascii(pool,offset,iadd(offset,size),"todo") then 1
  else if ieq(size,c_strlen("done")) andalso matches_ascii(pool,offset,iadd(offset,size),"done") then 2
  else 0

(* The pool is the term text being built: it is viewed through its capacity
   only for this read. *)
fun pool_task_status(pool: &Buf >> _,offset: int,size: int): int = let
  val () = buf_index_var(pool)
  val code = task_status_code(pool,offset,size)
  val () = buf_unindex_var(pool)
in code end

fun is_qop_task(qop: QOp): bool = case+ qop of
  | QTask() => true
  | QPlain() => false
  | QTag() => false
  | QWiki() => false
  | QHeading() => false
  | QFile() => false
  | QCode() => false

fun append_query_term{c:nat}(
  q: !BufN(c),start: int,finish: int,operator: QOp,pool: &Buf >> _,terms: &Buf >> _,omap: &Buf >> _
): void =
  if ilt(start,finish) then let
    val offset=buf_len(pool)
    val ()=fold_range_bufn(q,start,finish,pool,omap)
    val size=isub(buf_len(pool),offset)
    val auxiliary=if is_qop_task(operator) then pool_task_status(pool,offset,size) else 0
    val ()=ix_push32(terms,qop_code(operator))
    val ()=ix_push32(terms,offset)
    val ()=ix_push32(terms,size)
  in ix_push32(terms,auxiliary) end else ()

fun parse_quoted_term{c,n,p:nat | p < n; n <= c}(q: !BufN(c),p: int(p),n: int(n),pool: &Buf >> _,terms: &Buf >> _,omap: &Buf >> _
): [r:int | p < r; r <= n] int(r) = let
  val start=p + 1
  val finish=scan_quote(q,n,start)
  val ()=append_query_term(q,start,finish,QPlain(),pool,terms,omap)
in if finish < n then finish + 1 else finish end

(* An operator prefix never reaches past n (matches_ascii), and the word after
   it starts at a non-blank byte or an operator, so the term consumes a byte. *)
fun parse_unquoted_term{c,n,p:nat | p < n; n <= c}(q: !BufN(c),p: int(p),n: int(n),pool: &Buf >> _,terms: &Buf >> _,omap: &Buf >> _
): [r:int | p < r; r <= n] int(r) = let
  var skip: int=0
  val operator=detect_query_operator(q,p,n,skip)
  val start=airlock_int(iadd(p,skip))
in
  if start >= p then (
    if start <= n then let
      val finish=scan_word(q,n,start)
      val ()=append_query_term(q,start,finish,operator,pool,terms,omap)
    in if finish > p then finish else p + 1 end
    else p + 1
  ) else p + 1
end

fun parse_term{c,n,p:nat | p < n; n <= c}(q: !BufN(c),p: int(p),n: int(n),pool: &Buf >> _,terms: &Buf >> _,omap: &Buf >> _
): [r:int | p < r; r <= n] int(r) =
  if ieq(bufn_get(q,p),CHAR_QUOTE) then parse_quoted_term(q,p,n,pool,terms,omap)
  else parse_unquoted_term(q,p,n,pool,terms,omap)

(* left bounds the bytes still to parse (n - p); every term consumes at least
   one byte. *)
fun parse_loop_left {c,n,p,k:nat | p <= n; n <= c} .<k>. (left: int(k), q: !BufN(c), p: int(p), n: int(n), cnt: int, pool: &Buf >> _, terms: &Buf >> _, omap: &Buf >> _): int =
  if left = 0 then cnt
  else if ige(cnt, MAX_QUERY_TERMS) then cnt
  else if p >= n then cnt
  else let
    val p0 = skip_ws(q, n, p)
  in
    if p0 >= n then cnt
    else let
      val cur_terms = buf_len(terms)
      val p1 = parse_term(q, p0, n, pool, terms, omap)
      val added = (if igt(buf_len(terms), cur_terms) then 1 else 0) : int
    in
      parse_loop_left(left - 1, q, p1, n, iadd(cnt, added), pool, terms, omap)
    end
  end

fun parse_checked{c:nat}(q: !BufN(c), len: int, pool: &Buf >> _, terms: &Buf >> _, omap: &Buf >> _): int = let
  val n = airlock_int(len)
in
  if n >= 0 then (
    if n <= bufn_capacity(q) then parse_loop_left(n, q, 0, n, 0, pool, terms, omap) else anth_die_int()
  ) else anth_die_int()
end

fun parse_open{c:nat}(q: !BufN(c), len: int, pool: &Buf >> _, terms: &Buf >> _): int = let
  var omap = buf_make(IX_QUERY_PARSE_OMAP_INITIAL_BYTES)
  val cnt = parse_checked(q, len, pool, terms, omap)
  val () = buf_free(omap)
in cnt end

(* The query is parsed from an owned copy indexed by its capacity: the length
   is checked once against it, every byte read after that is proven. *)
implement ix_query_parse(q, pool, terms) = let
  val n = buf_len(q)
  val () = buf_set_len(pool, 0)
  val () = buf_set_len(terms, 0)
  var copy = buf_make(n)
  val () = buf_append_at(copy, q, 0, n)
  val () = buf_index_var(copy)
  val cnt = parse_open(copy, n, pool, terms)
  val () = buf_unindex_var(copy)
  val () = buf_free(copy)
in
  cnt
end
