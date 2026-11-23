(* Where the parse goes on after a fence: past the closing fence line (found at
   cs >= nxt, so the line after it starts after cur), or at the end of the text
   when no fence closes. Both are past cur (cur < nxt <= t). *)
fun fence_next{n,t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: !DocOf(n, t), r: Option_vt([cs:int | nxt <= cs; cs < t] int(cs)), len: int(t), cur: int(cur), nxt: int(nxt)
): blk_end(cur, t) =
  case+ r of
  | ~Some_vt(cs) => line_next_lt(d, cs, len)
  | ~None_vt() => len

fun parse_fenced_code{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, ls: int(cur), le: int, p: int, ch: int, flen: int, ln_end: int(nxt),
  tl: int(t)
): blk_end(cur, t) = let
  var c_st: int = ~1
  var c_en: int = ~1
  val r = find_close_fence_at(d, ln_end, tl, ch, flen, c_st, c_en)
  val found = option_vt_is_some(r)
  val after = fence_next(d, r, tl, ls, ln_end)
  val code_end = (if found then c_en else tl)
  val f_t = (if ieq(ch, CHAR_TILDE) then FL_TILDE else 0)
  val f_c = (if found then FL_CLOSED else FL_ERROR)
  val c_node = add_child_node(d, stk, KCode, ls, code_end, flen, iadd(f_t, f_c))
in
  if ige(c_node, 0) then (
    code_add_children(d, c_node, p, flen, le, ln_end, found, c_st, c_en, code_end);
    after
  ) else ln_end
end

fun parse_hr{tD1:nat}(d: &DocText(tD1) >> DocText(tD1), stk: &Buf >> _, ls: int, le: int): void = let
  val _ = add_child_node(d, stk, KHr, ls, le, 0, 0)
in
end

fun parse_para_line{tD1:nat}(d: &DocText(tD1) >> DocText(tD1), stk: &Buf >> _, ls: int, le: int): void = let
  val p_node = add_child_node(d, stk, KPara, ls, le, 0, 0)
in
  if ige(p_node, 0) then let
    var sib: int = ~1
    val () = inl_parse_depth(d, p_node, ls, le, 0, sib)
    val () = doc_node_close(d, p_node, le, ls, le)
  in
  end else ()
end

fun parse_quote{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), stk: &Buf >> _, ls: int, le: int, p: int
): void = let
  val q_node = add_child_node(d, stk, KQuote, ls, le, 0, 0)
in
  if ige(q_node, 0) then let
    val content_st = (if is_byte_in(d, iadd(p, 1), le, CHAR_SPACE) then iadd(p, 2) else iadd(p, 1))
    val p_child = doc_node_add(d, KPara, content_st, le, q_node, ~1, 0, 0)
    val () = if ige(p_child, 0) then let
      var sib: int = ~1
      val () = inl_parse_depth(d, p_child, content_st, le, 0, sib)
      val () = doc_node_close(d, p_child, le, content_st, le)
    in
    end else ()
    val () = doc_node_close(d, q_node, le, content_st, le)
  in
  end else ()
end

fun parse_callout_name_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (d: !DocOf(n, t), p: int(p), e: int(e)): int =
  if p < e then let
    val b = doc_byte_at(d, p)
  in
    if ieq(b, CHAR_RBRACKET) orelse ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB) then p
    else parse_callout_name_at(d, p + 1, e)
  end else p

fun parse_callout_name{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): int = let
  val @(p0, e0) = text_span(d, p, le)
in
  parse_callout_name_at(d, p0, e0)
end

fun is_callout_head{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): bool =
  if ilt(iadd(p, 3), le) andalso is_byte_in(d, p, le, CHAR_LBRACKET) then is_byte_in(d, iadd(p, 1), le, CHAR_EXCL)
  else false

fun callout_fold_check{nD1,tD1:nat}(d: !DocOf(nD1, tD1), le: int, type_en: int, fold_aux: &int >> _, mark_end: &int >> _): void =
  if is_byte_in(d, type_en, le, CHAR_RBRACKET) then let
    val next_i = iadd(type_en, 1)
  in
    if is_byte_in(d, next_i, le, CHAR_MINUS) then (
      fold_aux := 2; mark_end := iadd(type_en, 2)
    ) else if is_byte_in(d, next_i, le, CHAR_PLUS) then (
      fold_aux := 1; mark_end := iadd(type_en, 2)
    ) else (
      fold_aux := 0; mark_end := next_i
    )
  end else mark_end := type_en

fun callout_add_head{tD1:nat}(d: &DocText(tD1) >> DocText(tD1), c_node: int, p: int, le: int, t_st: int, t_en: int, m2_en: int): int = let
  val head = doc_node_add(d, KCalloutHead, p, le, c_node, ~1, 0, 0)
  val m1 = doc_node_add(d, KMark, p, t_st, head, ~1, 0, 0)
  val info = doc_node_add(d, KInfo, t_st, t_en, head, m1, 0, 0)
  val m2 = doc_node_add(d, KMark, t_en, m2_en, head, info, 0, 0)
  val () = if ilt(m2_en, le) then let
    var sib: int = m2
    val () = inl_parse_depth(d, head, m2_en, le, 0, sib)
  in
  end else ()
  val () = doc_node_close(d, head, le, m2_en, le)
in
  head
end

fun callout_add_body{tD1:nat}(d: &DocText(tD1) >> DocText(tD1), c_node: int, previous: int, start: int, finish: int): int =
  if ilt(start, finish) then let
    val body_p = doc_node_add(d, KPara, start, finish, c_node, previous, 0, 0)
    val () = if ige(body_p, 0) then let
      var sib: int = ~1
      val () = inl_parse_depth(d, body_p, start, finish, 0, sib)
      val () = doc_node_close(d, body_p, finish, start, finish)
    in
    end else ()
  in if ige(body_p, 0) then body_p else previous end else previous

fun callout_body_start{nD1,tD1:nat}(d: !DocOf(nD1, tD1), start: int, finish: int): int = let
  var columns: int = 0
  var position: int = start
  val () = indent_cols(d, start, finish, columns, position)
in
  if is_byte_in(d, position, finish, CHAR_GT) then let
    val content = iadd(position, 1)
  in if is_byte_in(d, content, finish, CHAR_SPACE) then iadd(content, 1) else content end
  else ~1
end

(* One quote line per step; each starts strictly after the one before it, so
   t - line falls. It returns the line it stopped at, line <= q <= t. *)
fun callout_body_lines_at{t,line:nat | line <= t} .<t-line>. (
  d: &DocText(t) >> DocText(t), tl: int(t), node: int, line: int(line), previous: int, finish: &int >> _
): [q:int | line <= q; q <= t] int(q) =
  if line < tl then let
    val line_finish = line_end_at(d, line, line, tl)
    val content = callout_body_start(d, line, line_finish)
  in if ilt(content, 0) then line else let
    val sibling = callout_add_body(d, node, previous, content, line_finish)
    val () = finish := line_finish
    val line_after = line_next_lt(d, line, tl)
  in callout_body_lines_at(d, tl, node, line_after, sibling, finish) end end
  else line

(* nxt is the line after the head line; the body lines follow it. *)
fun parse_callout_block{t,cur,nxt:nat | cur < nxt; nxt <= t}(
  d: &DocText(t) >> DocText(t), stk: &Buf >> _, ls: int(cur), le: int, p: int, nxt: int(nxt), tl: int(t)
): blk_end(cur, t) = let
  val type_st = iadd(p, 2)
  val type_en = parse_callout_name(d, type_st, le)
  var fold_aux: int = 0
  var mark_end: int = type_en
  val () = callout_fold_check(d, le, type_en, fold_aux, mark_end)
  val mark2_en = (if is_space_tab_in(d, mark_end, le) then iadd(mark_end, 1) else mark_end)
  var callout_end: int = le
  val c_node = add_child_node(d, stk, KCallout, ls, le, fold_aux, 0)
in
  if ige(c_node, 0) then let
    val head = callout_add_head(d, c_node, p, le, type_st, type_en, mark2_en)
    val next_line = callout_body_lines_at(d, tl, c_node, nxt, head, callout_end)
    val () = doc_node_close(d, c_node, callout_end, p, callout_end)
  in
    next_line
  end else nxt
end

fun is_task_box{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): bool =
  ilt(iadd(p, 3), le) andalso is_byte_in(d, p, le, CHAR_LBRACKET) andalso is_byte_in(d, iadd(p, 2), le, CHAR_RBRACKET)
  andalso is_byte_in(d, iadd(p, 3), le, CHAR_SPACE)

(* The marker ("- " or "12. ") spans width bytes from p, its space included. *)
fun list_item_add_children{tD1:nat}(d: &DocText(tD1) >> DocText(tD1), li: int, p: int, width: int, le: int): void = let
  val m1 = doc_node_add(d, KMark, p, iadd(p, width), li, ~1, 0, 0)
  val p_st = iadd(p, width)
  val has_task = is_task_box(d, p_st, le)
  val task_node = (if has_task then doc_node_add(d, KTask, p_st, iadd(p_st, 4), li, m1, 0, 0) else ~1)
  val last_s = (if has_task then task_node else m1)
  val content_st = (if has_task then iadd(p_st, 4) else p_st)
  val para = doc_node_add(d, KPara, content_st, le, li, last_s, 0, 0)
  val () = if ige(para, 0) then let
    var sib: int = ~1
    val () = inl_parse_depth(d, para, content_st, le, 0, sib)
    val () = doc_node_close(d, para, le, content_st, le)
  in
  end else ()
  val () = doc_node_close(d, li, le, content_st, le)
in
end

(* One list line: KUl (bullet) or KOl (ordered) > KLi > Mark, Task?, Para. *)
fun parse_list_line{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), stk: &Buf >> _, ls: int, le: int, p: int, list: NodeKind, width: int
): void = let
  val ul = add_child_node(d, stk, list, ls, le, 0, 0)
in
  if ige(ul, 0) then let
    val li = doc_node_add(d, KLi, ls, le, ul, ~1, 0, 0)
    val () = list_item_add_children(d, li, p, width, le)
    val () = doc_node_close(d, ul, le, ls, le)
  in
  end else ()
end

fun parse_list_item{tD1:nat}(d: &DocText(tD1) >> DocText(tD1), stk: &Buf >> _, ls: int, le: int, p: int): void =
  parse_list_line(d, stk, ls, le, p, KUl, 2)

fun is_ascii_digit(b: int): bool = ige(b, CHAR_ZERO) andalso ile(b, CHAR_NINE)

fun count_digits_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
  d: !DocOf(n, t), p: int(p), e: int(e), c: int
): int =
  if p < e then (
    if is_ascii_digit(doc_byte_at(d, p)) then count_digits_at(d, p + 1, e, iadd(c, 1)) else c
  ) else c

(* Number of leading digits at p (the line ends at le). *)
fun ordered_digits{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): int = let
  val @(p0, e0) = text_span(d, p, le)
in
  count_digits_at(d, p0, e0, 0)
end

(* CommonMark ordered marker: 1 to 9 digits, "." or ")", then a space or tab.
   Width of the marker with its space, or 0 when p does not start one. *)
fun ordered_marker_width{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): int = let
  val n = ordered_digits(d, p, le)
  val q = iadd(p, n)
in
  if ilt(n, 1) orelse igt(n, 9) then 0
  else if ilt(iadd(q, 1), le) andalso (is_byte_in(d, q, le, CHAR_DOT) orelse is_byte_in(d, q, le, CHAR_RPAREN))
    andalso is_space_tab_in(d, iadd(q, 1), le) then iadd(n, 2)
  else 0
end

fun parse_table_delim{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, prev: int, ls: int, le: int
): int =
  doc_node_add(d, KTableDelim, ls, le, parent, prev, 0, 0)

(* The end of the table cell starting at p: the next pipe, or e. *)
fun cell_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
  d: !DocOf(n, t), p: int(p), e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
  if p < e then (
    if ieq(doc_byte_at(d, p), CHAR_PIPE) then p else cell_end_at(d, p + 1, e)
  ) else p

(* One cell per step: p is a pipe inside [p, le), the cell ends at or after
   p + 1 and the next step starts there, so le - p falls. *)
fun parse_table_cells_at{t,p,le:nat | p <= le; le <= t} .<le-p>. (
  d: &DocText(t) >> DocText(t), row: int, p: int(p), le: int(le), prev: int, col: int
): void =
  if p < le then (
    if ieq(doc_byte_at(d, p), CHAR_PIPE) then let
      val m = doc_node_add(d, KMark, p, p + 1, row, prev, 0, 0)
      val cell_st = p + 1
      val cell_en = cell_end_at(d, cell_st, le)
    in
      if cell_en > cell_st then let
        val cell = doc_node_add(d, KTableCell, cell_st, cell_en, row, m, col, 0)
        var sib: int = ~1
        val () = inl_parse_depth(d, cell, cell_st, cell_en, 0, sib)
        val () = doc_node_close(d, cell, cell_en, cell_st, cell_en)
      in
        parse_table_cells_at(d, row, cell_en, le, cell, iadd(col, 1))
      end else parse_table_cells_at(d, row, cell_en, le, m, col)
    end else ()
  ) else ()

fun parse_table_cells{tD1:nat}(d: &DocText(tD1) >> DocText(tD1), row: int, p: int, le: int, prev: int, col: int): void = let
  val @(p0, e0) = text_span(d, p, le)
in
  parse_table_cells_at(d, row, p0, e0, prev, col)
end
