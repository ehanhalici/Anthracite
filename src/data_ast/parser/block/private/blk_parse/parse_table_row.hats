fun parse_table_row{t,ls,le:nat | ls <= le; le <= t}(
  d: &DocText(t) >> DocText(t), parent: int, prev: int, ls: int(ls), le: int(le), is_header: bool
): int = let
  val flg = (if is_header then FL_HEADER_ROW else 0)
  val r_node = doc_node_add(d, KTableRow, ls, le, parent, prev, 0, flg)
in
  if ige(r_node, 0) then let
    val () = parse_table_cells(d, r_node, ls, le, ~1, 0)
    val () = doc_node_close(d, r_node, le, ls, le)
  in
    r_node
  end else ~1
end

fun is_delim_char(b: int): bool =
  ieq(b, CHAR_MINUS) orelse ieq(b, CHAR_COLON) orelse ieq(b, CHAR_PIPE) orelse ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB)

fun check_is_delim_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (d: !DocOf(n, t), p: int(p), e: int(e)): bool =
  if p < e then (
    if is_delim_char(doc_byte_at(d, p)) then check_is_delim_at(d, p + 1, e) else false
  ) else true

fun has_byte_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (d: !DocOf(n, t), p: int(p), e: int(e), c: int): bool =
  if p < e then (if ieq(doc_byte_at(d, p), c) then true else has_byte_at(d, p + 1, e, c)) else false

(* A delimiter row (GFM): only '-', ':', '|' and blanks, with at least one '-'.
   An empty or blank line is not one: it ends a table, it never starts one. *)
fun is_table_delim_line{n,t,p,e:nat | p <= e; e <= t}(d: !DocOf(n, t), p: int(p), le: int(e)): bool =
  check_is_delim_at(d, p, le) andalso has_byte_at(d, p, le, CHAR_MINUS)

(* The table node over ls1 .. tbl_end with its header row and delimiter row: the
   table node and the delimiter node, or ~1 / ~1 when the node limit stopped it. *)
fun table_head{t,a1,b1,a2,b2:nat | a1 <= b1; b1 <= t; a2 <= b2; b2 <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, ls1: int(a1), le1: int(b1), ls2: int(a2), le2: int(b2), tbl_end: int
): @(int, int) = let
  val t_node = add_child_node(d, stk, KTable, ls1, tbl_end, 0, 0)
in
  if ige(t_node, 0) then let
    val r1 = parse_table_row(d, t_node, ~1, ls1, le1, true)
    val d1 = parse_table_delim(d, t_node, r1, ls2, le2)
  in
    @(t_node, d1)
  end else @(~1, ~1)
end

fun try_heading{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), p: int(p), b: int
): Option_vt(blk_end(cur, t)) =
  if ieq(b, CHAR_HASH) then let
    val hashes = count_char(d, p, le, 35)
  in
    if ige(hashes, 1) andalso ile(hashes, 6) andalso (
      p + hashes >= le orelse is_space_tab_in(d, p + hashes, le)
    ) then (parse_atx_heading(d, stk, cur, le, p, hashes); Some_vt(nxt))
    else None_vt()
  end else None_vt()

fun try_fence{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), len: int(t), p: int(p), b: int
): Option_vt(blk_end(cur, t)) =
  if ieq(b, CHAR_BACKTICK) orelse ieq(b, CHAR_TILDE) then let
    val fence_n = count_char(d, p, le, b)
  in
    if ige(fence_n, 3) then Some_vt(parse_fenced_code(d, stk, cur, le, p, b, fence_n, nxt, len))
    else None_vt()
  end else None_vt()

fun try_quote_callout{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), len: int(t), p: int(p), b: int
): Option_vt(blk_end(cur, t)) =
  if ieq(b, CHAR_GT) then let
    val c_st = skip_byte(d, p + 1, le, CHAR_SPACE)
  in
    if c_st + 3 < le then (
      if is_callout_head(d, c_st, le) then Some_vt(parse_callout_block(d, stk, cur, le, c_st, nxt, len))
      else (parse_quote(d, stk, cur, le, p); Some_vt(nxt))
    ) else (parse_quote(d, stk, cur, le, p); Some_vt(nxt))
  end else None_vt()

fun is_ul_bullet_byte(b: int): bool =
  ieq(b, CHAR_MINUS) orelse ieq(b, CHAR_STAR) orelse ieq(b, CHAR_PLUS)

(* A table: this line, a delimiter line (at nxt) and, when there is one, a body
   line. The table ends after the last line it took: that line starts at or
   after nxt and the line after it starts strictly later (line_next_lt), so the
   result is past cur. A table node that could not be added leaves the line
   to the next step (nxt). *)
(* The body rows: every following line that is not blank and holds a pipe (a
   blank line or a line without a pipe ends the table). Returns the end of the
   last row and the start of the first line after the table; each step moves
   to a later line, so t - s falls. *)
fun table_rows{t,s:nat | s <= t} .<t-s>. (
  d: &DocText(t) >> DocText(t), t_node: int, prev: int, st: int(s), len: int(t), last_le: int
): [q:nat | s <= q; q <= t] @(int, int(q)) =
  if st < len then let
    val le = line_end(d, st)
  in
    if le > st then (
      if has_byte_at(d, st, le, CHAR_PIPE) then let
        val next = line_next_lt(d, st, len)
        val r = parse_table_row(d, t_node, prev, st, le, false)
      in
        if ige(r, 0) then table_rows(d, t_node, r, next, len, le) else @(le, next)
      end else @(last_le, st))
    else @(last_le, st)
  end else @(last_le, st)

fun table_block_end{t,cur,nxt,le,l2:nat | cur < nxt; nxt < t; cur <= le; le <= t; nxt <= l2; l2 <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), len: int(t), l2_le: int(l2)
): blk_end(cur, t) = let
  val @(t_node, d1) = table_head(d, stk, cur, le, nxt, l2_le, l2_le)
in
  if ige(t_node, 0) then let
    val body = line_next_lt(d, nxt, len)
    val @(last_le, q) = table_rows(d, t_node, d1, body, len, l2_le)
    val () = doc_node_close(d, t_node, last_le, cur, last_le)
  in q end else nxt
end

fun try_list_or_table{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), len: int(t), p: int(p), b: int
): Option_vt(blk_end(cur, t)) =
  if is_ul_bullet_byte(b) then (
    if p + 1 < le then (
      if is_space_or_tab(doc_byte_at(d, p + 1)) then (parse_list_item(d, stk, cur, le, p); Some_vt(nxt))
      else None_vt()
    ) else None_vt()
  ) else if is_ascii_digit(b) then (
    case+ ordered_marker_width(d, p, le) of
    | ~Some_vt(mw) => (parse_list_line(d, stk, cur, le, p, KOl, mw); Some_vt(nxt))
    | ~None_vt() => None_vt()
  ) else if ieq(b, CHAR_PIPE) then (
    if nxt < len then let
      val l2_le = line_end(d, nxt)
    in
      if igt(l2_le, 0) andalso is_table_delim_line(d, nxt, l2_le)
      then Some_vt(table_block_end(d, stk, cur, le, nxt, len, l2_le))
      else None_vt()
    end else None_vt()
  ) else None_vt()

fun try_hr{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), p: int(p), b: int
): Option_vt(blk_end(cur, t)) = let
  val run = count_char(d, p, le, b)
  val rest_blank = is_blank(d, p + run, le)
in
  if (ieq(b, CHAR_MINUS) orelse ieq(b, CHAR_STAR) orelse ieq(b, CHAR_UNDERSCORE)) andalso ige(run, 3)
     andalso rest_blank then (
    parse_hr(d, stk, cur, le); Some_vt(nxt)
  ) else None_vt()
end

fun try_frontmatter{t,cur,nxt,le:nat | cur < nxt; nxt <= t; cur <= le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), len: int(t)
): Option_vt(blk_end(cur, t)) =
  if ieq(cur, 0) andalso ige(le, 3) andalso is_byte_in(d, 0, le, CHAR_MINUS)
     andalso is_byte_in(d, 1, le, CHAR_MINUS) andalso is_byte_in(d, 2, le, CHAR_MINUS) then let
    var c_st: int = ~1
    var c_en: int = ~1
  in
    case+ find_close_fence_at(d, nxt, len, 45, 3, c_st, c_en) of
    | ~Some_vt(cs) => let
        val fm = add_child_node(d, stk, KFm, 0, c_en, 0, 0)
        val () = if ige(fm, 0) then let
          val m1 = doc_node_add(d, KMark, 0, 3, fm, ~1, 0, 0)
          val raw = (if igt(c_st, nxt) then doc_node_add(d, KRaw, nxt, isub(c_st, 1), fm, m1, 0, 0) else m1)
          val _ = doc_node_add(d, KMark, c_st, c_en, fm, raw, 0, 0)
          val () = doc_node_close(d, fm, c_en, nxt, isub(c_st, 1))
        in
        end else ()
      in
        Some_vt(line_next_lt(d, cs, len))
      end
    | ~None_vt() => None_vt()
  end else None_vt()

(* The position of the first "]:" in [p, e), or ~1: the pair needs two bytes. *)
fun find_fndef_colon_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
  d: !DocOf(n, t), p: int(p), e: int(e)
): Option_vt([q:int | p <= q; q + 2 <= e] int(q)) =
  if p + 1 < e then (
    if ieq(doc_byte_at(d, p), CHAR_RBRACKET) andalso ieq(doc_byte_at(d, p + 1), CHAR_COLON) then Some_vt(p)
    else find_fndef_colon_at(d, p + 1, e)
  ) else None_vt()

fun find_fndef_colon{n,t,p,e:nat | p <= e; e <= t}(
  d: !DocOf(n, t), p: int(p), le: int(e)
): Option_vt([q:int | p <= q; q + 2 <= e] int(q)) =
  find_fndef_colon_at(d, p, le)

fun parse_footnote_body{t,s,f:nat | s <= f; f <= t}(
  d: &DocText(t) >> DocText(t), parent: int, start: int(s), finish: int(f), previous: int
): void = let
  val paragraph=doc_node_add(d,KPara,start,finish,parent,previous,0,0)
in if ige(paragraph,0) then let
  var sibling: int = ~1
  val ()=inl_parse_depth(d,paragraph,start,finish,0,sibling)
val () = doc_node_close(d,paragraph,finish,start,finish)
in end else () end

fun try_fndef_at{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p + 1 < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), p: int(p)
): Option_vt(blk_end(cur, t)) =
  case+ find_fndef_colon(d, p + 2, le) of
    | ~Some_vt(colon) => let
        val fnd = add_child_node(d, stk, KFndef, cur, le, 0, 0)
        val () = if ige(fnd, 0) then let
          val fn_mark_en = colon + 2
          val fn_node = doc_node_add(d, KFn, p, fn_mark_en, fnd, ~1, 0, 0)
          val c_st = skip_space_tab(d, fn_mark_en, le)
          val ()=parse_footnote_body(d,fnd,c_st,le,fn_node)
          val () = doc_node_close(d, fnd, le, c_st, le)
        in
        end else ()
      in
        Some_vt(nxt)
      end
    | ~None_vt() => None_vt()
  

fun try_fndef{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), p: int(p), b: int
): Option_vt(blk_end(cur, t)) =
  if ieq(b, CHAR_LBRACKET) then (
    if p + 1 < le then (
      if ieq(doc_byte_at(d, p + 1), CHAR_CARET) then try_fndef_at(d, stk, cur, le, nxt, p) else None_vt()
    ) else None_vt()
  ) else None_vt()

(* Every line is some block: the paragraph is the last resort, so a dispatch
   never declines and always ends past cur (the type). *)
fun dispatch_plain_block{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), len: int(t), p: int(p), b: int
): blk_end(cur, t) =
  case+ try_list_or_table(d, stk, cur, le, nxt, len, p, b) of
  | ~Some_vt(q) => q
  | ~None_vt() =>
    (case+ try_fndef(d, stk, cur, le, nxt, p, b) of
    | ~Some_vt(q) => q
    | ~None_vt() =>
      (case+ try_hr(d, stk, cur, le, nxt, p, b) of
      | ~Some_vt(q) => q
      | ~None_vt() => (parse_para_line(d, stk, cur, le); nxt)))

fun dispatch_fenced_block{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), len: int(t), p: int(p), b: int
): blk_end(cur, t) =
  case+ try_fence(d, stk, cur, le, nxt, len, p, b) of
  | ~Some_vt(q) => q
  | ~None_vt() =>
    (case+ try_quote_callout(d, stk, cur, le, nxt, len, p, b) of
    | ~Some_vt(q) => q
    | ~None_vt() => dispatch_plain_block(d, stk, cur, le, nxt, len, p, b))

fun dispatch_heading{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), len: int(t), p: int(p), b: int
): blk_end(cur, t) =
  case+ try_heading(d, stk, cur, le, nxt, p, b) of
  | ~Some_vt(q) => q
  | ~None_vt() => dispatch_fenced_block(d, stk, cur, le, nxt, len, p, b)

(* b is the byte at p, a position inside the line (the caller read it). *)
fun dispatch_line{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int(le), nxt: int(nxt), len: int(t), p: int(p), b: int
): blk_end(cur, t) =
  if ieq(cur, 0) then (
    case+ try_frontmatter(d, stk, cur, le, nxt, len) of
    | ~Some_vt(q) => q
    | ~None_vt() => dispatch_heading(d, stk, cur, le, nxt, len, p, b)
  ) else dispatch_heading(d, stk, cur, le, nxt, len, p, b)


(* Resync table: entry m of n holds (start, old index) at words 2m and 2m+1;
   8n <= c bytes, checked once where the table is opened (blk_parse_until). *)
fun resync_word{c,n:nat | 8*n <= c}{m:nat | m < n}{f:nat | f < 2}(
  resync: !BufN(c), count: int(n), m: int(m), field: int(f)
): int = bufn_get32(resync, 2*m + field)

(* Binary search over entries lo..hi (static, hi < n); the candidate count
   hi+1-lo strictly shrinks, and mid stays inside the table by construction. *)
fun bsearch_resync_range{c,n:nat | 8*n <= c}{lo,hi:int | 0 <= lo; lo <= hi+1; hi < n} .<hi+1-lo>. (
  resync: !BufN(c), nres: int(n), target: int, lo: int(lo), hi: int(hi)
): int =
  if lo > hi then ~1
  else let
    val mid = lo + (hi - lo) / 2
    val st = resync_word(resync, nres, mid, 0)
  in
    if ieq(st, target) then resync_word(resync, nres, mid, 1)
    else if ilt(st, target) then bsearch_resync_range(resync, nres, target, mid + 1, hi)
    else bsearch_resync_range(resync, nres, target, lo, mid - 1)
  end
