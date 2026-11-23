fun parse_table_row{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, prev: int, ls: int, le: int, is_header: bool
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

fun is_table_delim_line{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): bool = let
  val @(p0, e0) = text_span(d, p, le)
in
  check_is_delim_at(d, p0, e0)
end

fun parse_table_block{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), stk: &Buf >> _, ls1: int, le1: int, ls2: int, le2: int, ls3: int, le3: int
): bool = let
  val tbl_end = (if igt(le3, 0) then le3 else le2)
  val t_node = add_child_node(d, stk, KTable, ls1, tbl_end, 0, 0)
in
  if ige(t_node, 0) then let
    val r1 = parse_table_row(d, t_node, ~1, ls1, le1, true)
    val d1 = parse_table_delim(d, t_node, r1, ls2, le2)
    val _ = (if igt(le3, 0) then parse_table_row(d, t_node, d1, ls3, le3, false) else ~1)
    val () = doc_node_close(d, t_node, tbl_end, ls1, tbl_end)
  in
    true
  end else false
end

fun try_heading{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), p: int, b: int
): Option_vt(blk_end(cur, t)) =
  if ieq(b, CHAR_HASH) then let
    val hashes = count_char(d, p, le, 35)
  in
    if ige(hashes, 1) andalso ile(hashes, 6) andalso (
      ige(iadd(p, hashes), le) orelse is_space_tab_in(d, iadd(p, hashes), le)
    ) then (parse_atx_heading(d, stk, cur, le, p, hashes); Some_vt(nxt))
    else None_vt()
  end else None_vt()

fun try_fence{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), len: int(t), p: int, b: int
): Option_vt(blk_end(cur, t)) =
  if (ieq(b, CHAR_BACKTICK) orelse ieq(b, CHAR_TILDE)) andalso ige(count_char(d, p, le, b), 3) then let
    val fence_n = count_char(d, p, le, b)
  in
    Some_vt(parse_fenced_code(d, stk, cur, le, p, b, fence_n, nxt, len))
  end else None_vt()

fun try_quote_callout{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), len: int(t), p: int, b: int
): Option_vt(blk_end(cur, t)) =
  if ieq(b, CHAR_GT) then let
    val c_st = (if is_byte_in(d, iadd(p, 1), le, CHAR_SPACE) then iadd(p, 2) else iadd(p, 1))
  in
    if is_callout_head(d, c_st, le) then Some_vt(parse_callout_block(d, stk, cur, le, c_st, nxt, len))
    else (parse_quote(d, stk, cur, le, p); Some_vt(nxt))
  end else None_vt()

fun is_ul_bullet_byte(b: int): bool =
  ieq(b, CHAR_MINUS) orelse ieq(b, CHAR_STAR) orelse ieq(b, CHAR_PLUS)

(* A table: this line, a delimiter line (at nxt) and, when there is one, a body
   line. The table ends after the last line it took: that line starts at or
   after nxt and the line after it starts strictly later (line_next_lt), so the
   result is past cur. A table node that could not be added leaves the line
   to the next step (nxt). *)
fun table_block_end{t,cur,nxt:nat | cur < nxt; nxt < t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), len: int(t), l2_le: int
): blk_end(cur, t) = let
  val l3_st = line_next_at(d, nxt, len)
in
  if l3_st < len then let
    val l3_le = line_end(d, l3_st)
    val ok = parse_table_block(d, stk, cur, le, nxt, l2_le, l3_st, l3_le)
  in
    if ok then (if igt(l3_le, 0) then line_next_lt(d, l3_st, len) else line_next_lt(d, nxt, len)) else nxt
  end else let
    val ok = parse_table_block(d, stk, cur, le, nxt, l2_le, l3_st, ~1)
  in
    if ok then line_next_lt(d, nxt, len) else nxt
  end
end

fun try_list_or_table{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), len: int(t), p: int, b: int
): Option_vt(blk_end(cur, t)) =
  if is_ul_bullet_byte(b) andalso is_space_tab_in(d, iadd(p, 1), le) then (
    parse_list_item(d, stk, cur, le, p); Some_vt(nxt)
  ) else if is_ascii_digit(b) andalso igt(ordered_marker_width(d, p, le), 0) then (
    let val mw = ordered_marker_width(d, p, le) in parse_list_line(d, stk, cur, le, p, KOl, mw); Some_vt(nxt) end
  ) else if ieq(b, CHAR_PIPE) then (
    if nxt < len then let
      val l2_le = line_end(d, nxt)
    in
      if igt(l2_le, 0) andalso is_table_delim_line(d, nxt, l2_le)
      then Some_vt(table_block_end(d, stk, cur, le, nxt, len, l2_le))
      else None_vt()
    end else None_vt()
  ) else None_vt()

fun try_hr{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), p: int, b: int
): Option_vt(blk_end(cur, t)) = let
  val run = count_char(d, p, le, b)
  val rest_blank = is_blank(d, iadd(p, run), le)
in
  if (ieq(b, CHAR_MINUS) orelse ieq(b, CHAR_STAR) orelse ieq(b, CHAR_UNDERSCORE)) andalso ige(run, 3)
     andalso rest_blank then (
    parse_hr(d, stk, cur, le); Some_vt(nxt)
  ) else None_vt()
end

fun try_frontmatter{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), len: int(t)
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
fun find_fndef_colon_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (d: !DocOf(n, t), p: int(p), e: int(e)): int =
  if p + 1 < e then (
    if ieq(doc_byte_at(d, p), CHAR_RBRACKET) andalso ieq(doc_byte_at(d, p + 1), CHAR_COLON) then p
    else find_fndef_colon_at(d, p + 1, e)
  ) else ~1

fun find_fndef_colon{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): int = let
  val @(p0, e0) = text_span(d, p, le)
in
  find_fndef_colon_at(d, p0, e0)
end

fun parse_footnote_body{tD1:nat}(d: &DocText(tD1) >> DocText(tD1),parent: int,start: int,finish: int,previous: int): void = let
  val paragraph=doc_node_add(d,KPara,start,finish,parent,previous,0,0)
in if ige(paragraph,0) then let
  var sibling: int = ~1
  val ()=inl_parse_depth(d,paragraph,start,finish,0,sibling)
val () = doc_node_close(d,paragraph,finish,start,finish)
in end else () end

fun try_fndef{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), p: int, b: int
): Option_vt(blk_end(cur, t)) =
  if ieq(b, CHAR_LBRACKET) andalso is_byte_in(d, iadd(p, 1), le, CHAR_CARET) then let
    val colon = find_fndef_colon(d, iadd(p, 2), le)
  in
    if igt(colon, 0) then let
      val fnd = add_child_node(d, stk, KFndef, cur, le, 0, 0)
      val () = if ige(fnd, 0) then let
        val fn_mark_en = iadd(colon, 2)
        val fn_node = doc_node_add(d, KFn, p, fn_mark_en, fnd, ~1, 0, 0)
        val c_st = (if is_space_tab_in(d, fn_mark_en, le) then iadd(fn_mark_en, 1) else fn_mark_en)
        val ()=parse_footnote_body(d,fnd,c_st,le,fn_node)
        val () = doc_node_close(d, fnd, le, c_st, le)
      in
      end else ()
    in
      Some_vt(nxt)
    end else None_vt()
  end else None_vt()

(* Every line is some block: the paragraph is the last resort, so a dispatch
   never declines and always ends past cur (the type). *)
fun dispatch_plain_block{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), len: int(t), p: int, b: int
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

fun dispatch_fenced_block{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), len: int(t), p: int, b: int
): blk_end(cur, t) =
  case+ try_fence(d, stk, cur, le, nxt, len, p, b) of
  | ~Some_vt(q) => q
  | ~None_vt() =>
    (case+ try_quote_callout(d, stk, cur, le, nxt, len, p, b) of
    | ~Some_vt(q) => q
    | ~None_vt() => dispatch_plain_block(d, stk, cur, le, nxt, len, p, b))

fun dispatch_heading{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), len: int(t), p: int, b: int
): blk_end(cur, t) =
  case+ try_heading(d, stk, cur, le, nxt, p, b) of
  | ~Some_vt(q) => q
  | ~None_vt() => dispatch_fenced_block(d, stk, cur, le, nxt, len, p, b)

(* b is the byte at p, a position inside the line (the caller read it). *)
fun dispatch_line{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, cur: int(cur), le: int, nxt: int(nxt), len: int(t), p: int, b: int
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
