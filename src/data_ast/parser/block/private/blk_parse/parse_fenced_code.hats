fun parse_fenced_code{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), stk: &Buf >> _, ls: int, le: int, p: int, ch: int, flen: int, ln_end: int,
  next_pos: &int >> _
): void = let
  var c_st: int = ~1
  var c_en: int = ~1
  val dlen = doc_len(d)
  val found = find_close_fence(d, ln_end, dlen, ch, flen, c_st, c_en)
  val code_end = (if found then c_en else dlen)
  val f_t = (if ieq(ch, CHAR_TILDE) then FL_TILDE else 0)
  val f_c = (if found then FL_CLOSED else FL_ERROR)
  val c_node = add_child_node(d, stk, KCode, ls, code_end, flen, iadd(f_t, f_c))
in
  if ige(c_node, 0) then (
    code_add_children(d, c_node, p, flen, le, ln_end, found, c_st, c_en, code_end);
    next_pos := (if found then line_next(d, c_st) else doc_len(d))
  ) else ()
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
    val _ = doc_node_close(d, p_node, le, ls, le)
  in
  end else ()
end

fun parse_quote{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), stk: &Buf >> _, ls: int, le: int, p: int
): void = let
  val q_node = add_child_node(d, stk, KQuote, ls, le, 0, 0)
in
  if ige(q_node, 0) then let
    val content_st = (if ilt(iadd(p, 1), le) andalso ieq(doc_byte_or_eof(d, iadd(p, 1)), CHAR_SPACE) then iadd(p, 2) else iadd(p, 1))
    val p_child = doc_node_add(d, KPara, content_st, le, q_node, ~1, 0, 0)
    val () = if ige(p_child, 0) then let
      var sib: int = ~1
      val () = inl_parse_depth(d, p_child, content_st, le, 0, sib)
      val _ = doc_node_close(d, p_child, le, content_st, le)
    in
    end else ()
    val _ = doc_node_close(d, q_node, le, content_st, le)
  in
  end else ()
end

fun parse_callout_name_left{nD1,tD1:nat}{k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), p: int): int =
  if left = 0 then p
  else let
    val b = doc_byte_or_eof(d, p)
  in
    if ieq(b, CHAR_RBRACKET) orelse ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB) then p
    else parse_callout_name_left(left - 1, d, iadd(p, 1))
  end

fun parse_callout_name{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): int =
  parse_callout_name_left(airlock_nat(imax(0, isub(le, p))), d, p)

fun is_callout_head{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): bool =
  if ilt(iadd(p, 3), le) andalso ieq(doc_byte_or_eof(d, p), CHAR_LBRACKET) andalso ieq(doc_byte_or_eof(d, iadd(p, 1)), CHAR_EXCL) then true
  else false

fun callout_fold_check{nD1,tD1:nat}(d: !DocOf(nD1, tD1), le: int, type_en: int, fold_aux: &int >> _, mark_end: &int >> _): void =
  if ilt(type_en, le) andalso ieq(doc_byte_or_eof(d, type_en), CHAR_RBRACKET) then let
    val next_i = iadd(type_en, 1)
  in
    if ilt(next_i, le) andalso ieq(doc_byte_or_eof(d, next_i), CHAR_MINUS) then (
      fold_aux := 2; mark_end := iadd(type_en, 2)
    ) else if ilt(next_i, le) andalso ieq(doc_byte_or_eof(d, next_i), CHAR_PLUS) then (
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
  val _ = doc_node_close(d, head, le, m2_en, le)
in
  head
end

fun callout_add_body{tD1:nat}(d: &DocText(tD1) >> DocText(tD1), c_node: int, previous: int, start: int, finish: int): int =
  if ilt(start, finish) then let
    val body_p = doc_node_add(d, KPara, start, finish, c_node, previous, 0, 0)
    val () = if ige(body_p, 0) then let
      var sib: int = ~1
      val () = inl_parse_depth(d, body_p, start, finish, 0, sib)
      val _ = doc_node_close(d, body_p, finish, start, finish)
    in
    end else ()
  in if ige(body_p, 0) then body_p else previous end else previous

fun callout_body_start{nD1,tD1:nat}(d: !DocOf(nD1, tD1), start: int, finish: int): int = let
  var columns: int = 0
  var position: int = start
  val () = indent_cols(d, start, finish, columns, position)
in
  if ilt(position, finish) andalso ieq(doc_byte_or_eof(d, position), CHAR_GT) then let
    val content = iadd(position, 1)
  in if ilt(content, finish) andalso ieq(doc_byte_or_eof(d, content), CHAR_SPACE) then iadd(content, 1) else content end
  else ~1
end

(* left bounds the bytes still to scan (doc_len - line); each line consumes at
   least one byte. *)
fun callout_body_lines_left{tD1:nat}{k:nat} .<k>. (
  left: int(k), d: &DocText(tD1) >> DocText(tD1), node: int, line: int, previous: int, finish: &int >> _
): int =
  if left = 0 then line
  else if ige(line, doc_len(d)) then line else let
    val line_finish = line_end(d, line)
    val content = callout_body_start(d, line, line_finish)
  in if ilt(content, 0) then line else let
    val sibling = callout_add_body(d, node, previous, content, line_finish)
    val () = finish := line_finish
    val line_after = line_next(d, line)
  in callout_body_lines_left(left - 1, d, node, line_after, sibling, finish) end end

fun callout_body_lines{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), node: int, line: int, previous: int, finish: &int >> _
): int =
  callout_body_lines_left(airlock_nat(imax(0, isub(doc_len(d), line))), d, node, line, previous, finish)

fun parse_callout_block{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), stk: &Buf >> _, ls: int, le: int, p: int,
  next_pos: &int >> _
): void = let
  val type_st = iadd(p, 2)
  val type_en = parse_callout_name(d, type_st, le)
  var fold_aux: int = 0
  var mark_end: int = type_en
  val () = callout_fold_check(d, le, type_en, fold_aux, mark_end)
  val mark2_en = (if ilt(mark_end, le) andalso is_space_or_tab(doc_byte_or_eof(d, mark_end)) then iadd(mark_end, 1) else mark_end)
  var callout_end: int = le
  val c_node = add_child_node(d, stk, KCallout, ls, le, fold_aux, 0)
in
  if ige(c_node, 0) then let
    val head = callout_add_head(d, c_node, p, le, type_st, type_en, mark2_en)
    val ls_next = line_next(d, ls)
    val next_line = callout_body_lines(d, c_node, ls_next, head, callout_end)
    val _ = doc_node_close(d, c_node, callout_end, p, callout_end)
    val () = next_pos := next_line
  in
  end else ()
end

fun is_task_box{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): bool =
  ilt(iadd(p, 3), le) andalso ieq(doc_byte_or_eof(d, p), CHAR_LBRACKET) andalso ieq(doc_byte_or_eof(d, iadd(p, 2)), CHAR_RBRACKET) andalso ieq(doc_byte_or_eof(d, iadd(p, 3)), CHAR_SPACE)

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
    val _ = doc_node_close(d, para, le, content_st, le)
  in
  end else ()
  val _ = doc_node_close(d, li, le, content_st, le)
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
    val _ = doc_node_close(d, ul, le, ls, le)
  in
  end else ()
end

fun parse_list_item{tD1:nat}(d: &DocText(tD1) >> DocText(tD1), stk: &Buf >> _, ls: int, le: int, p: int): void =
  parse_list_line(d, stk, ls, le, p, KUl, 2)

fun is_ascii_digit(b: int): bool = ige(b, CHAR_ZERO) andalso ile(b, CHAR_NINE)

(* Number of leading digits at p (at most left; the line ends at le). *)
fun ordered_digits{nD1,tD1:nat}{k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), p: int, le: int, n: int): int =
  if left = 0 then n
  else if ilt(iadd(p, n), le) andalso is_ascii_digit(doc_byte_or_eof(d, iadd(p, n))) then ordered_digits(left - 1, d, p, le, iadd(n, 1))
  else n

(* CommonMark ordered marker: 1 to 9 digits, "." or ")", then a space or tab.
   Width of the marker with its space, or 0 when p does not start one. *)
fun ordered_marker_width{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): int = let
  val n = ordered_digits(10, d, p, le, 0)
  val q = iadd(p, n)
in
  if ilt(n, 1) orelse igt(n, 9) then 0
  else if ilt(iadd(q, 1), le) andalso (ieq(doc_byte_or_eof(d, q), CHAR_DOT) orelse ieq(doc_byte_or_eof(d, q), CHAR_RPAREN))
    andalso is_space_or_tab(doc_byte_or_eof(d, iadd(q, 1))) then iadd(n, 2)
  else 0
end

fun parse_table_delim{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, prev: int, ls: int, le: int
): int =
  doc_node_add(d, KTableDelim, ls, le, parent, prev, 0, 0)

(* left = le - p bytes remain; each step consumes one, so the scan ends at le. *)
fun find_next_pipe_left{nD1,tD1:nat}{k:nat} .<k>. (left: int k, d: !DocOf(nD1, tD1), p: int): int =
  if left = 0 then ~1
  else if ieq(doc_byte_or_eof(d, p), CHAR_PIPE) then p
  else find_next_pipe_left(left - 1, d, iadd(p, 1))
fun find_next_pipe{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): int = find_next_pipe_left(airlock_nat(imax(0, isub(le, p))), d, p)

(* left bounds the bytes still to scan (le - p); every cell ends past its pipe. *)
fun parse_table_cells_left{tD1:nat}{k:nat} .<k>. (
  left: int(k), d: &DocText(tD1) >> DocText(tD1), row: int, p: int, le: int, prev: int, col: int
): void =
  if left = 0 then ()
  else if ige(p, le) then ()
  else if ieq(doc_byte_or_eof(d, p), CHAR_PIPE) then let
    val m = doc_node_add(d, KMark, p, iadd(p, 1), row, prev, 0, 0)
    val cell_st = iadd(p, 1)
    val pipe_pos = find_next_pipe(d, cell_st, le)
    val cell_en = (if ige(pipe_pos, 0) then pipe_pos else le)
  in
    if igt(cell_en, cell_st) then let
      val cell = doc_node_add(d, KTableCell, cell_st, cell_en, row, m, col, 0)
      var sib: int = ~1
      val () = inl_parse_depth(d, cell, cell_st, cell_en, 0, sib)
      val _ = doc_node_close(d, cell, cell_en, cell_st, cell_en)
    in
      parse_table_cells_left(left - 1, d, row, cell_en, le, cell, iadd(col, 1))
    end else parse_table_cells_left(left - 1, d, row, cell_en, le, m, col)
  end else ()

fun parse_table_cells{tD1:nat}(d: &DocText(tD1) >> DocText(tD1), row: int, p: int, le: int, prev: int, col: int): void =
  parse_table_cells_left(airlock_nat(imax(0, isub(le, p))), d, row, p, le, prev, col)
