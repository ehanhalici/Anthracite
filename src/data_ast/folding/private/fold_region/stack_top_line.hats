(* The top frame's word index comes from the stack length (data): proven once
   per access against the capacity, then read/written through the BufN view. *)
fun stack_word_get(stk: &Buf >> _, w: int): int = let
  val () = buf_index_var(stk)
  val word = airlock_word(w, bufn_capacity(stk))
  val v = bufn_get32(stk, word)
  val () = buf_unindex_var(stk)
in v end

fun stack_word_set(stk: &Buf >> _, w: int, v: int): void = let
  val () = buf_index_var(stk)
  val word = airlock_word(w, bufn_capacity(stk))
  val () = bufn_set32(stk, word, v)
  val () = buf_unindex_var(stk)
in end

fun stack_top_line(stk: &Buf >> _): int = let
  val base = stack_top_base_word(stk)
in
  if base < 0 then ~1 else stack_word_get(stk, iadd(base, STACK_FLD_LINE))
end

fun stack_top_ind(stk: &Buf >> _): int = let
  val base = stack_top_base_word(stk)
in
  if base < 0 then ~1 else stack_word_get(stk, iadd(base, STACK_FLD_IND))
end

fun stack_top_rank(stk: &Buf >> _): int = let
  val base = stack_top_base_word(stk)
in
  if base < 0 then 0 else stack_word_get(stk, iadd(base, STACK_FLD_RANK))
end

fun stack_top_last(stk: &Buf >> _): int = let
  val base = stack_top_base_word(stk)
in
  if base < 0 then ~1 else stack_word_get(stk, iadd(base, STACK_FLD_LAST))
end

fun stack_set_top_last(stk: &Buf >> _, last: int): void = let
  val base = stack_top_base_word(stk)
in
  if base >= 0 then stack_word_set(stk, iadd(base, STACK_FLD_LAST), last) else ()
end

fun stack_extend_last(stk: &Buf >> _, line: int): void = let
  val last = stack_top_last(stk)
in
  stack_set_top_last(stk, imax(last, line))
end

fun stack_propagate_last(stk: &Buf >> _, last: int): void =
  if stack_is_empty(stk) then () else stack_extend_last(stk, last)

fun stack_pop_one(
  stk: &Buf >> _, regions: &Buf >> _, close_line: int, d: !Doc
): void = let
  val len = buf_len(stk)
in
  if ige(len, SIZEOF_STACKFRAME) then let
    val line = stack_top_line(stk)
    val rank = stack_top_rank(stk)
    val last = stack_top_last(stk)
    val () = buf_set_len(stk, isub(len, SIZEOF_STACKFRAME))
    val () = stack_propagate_last(stk, last)
  in
    if igt(rank, 0) then (
      if igt(close_line, iadd(line, 1)) then
        fold_region_append(regions, line, close_line, doc_line_start(d, line), FR_HEADING)
      else ()
    ) else if igt(last, line) then
      fold_region_append(regions, line, iadd(last, 1), doc_line_start(d, line), FR_PLAIN)
    else ()
  end else ()
end

(* left = frames on the stack; every recursive step pops exactly one frame. *)
fun stack_unwind_heading_left {k:nat} .<k>. (
  left: int(k), stk: &Buf >> _, regions: &Buf >> _, rank: int, cur_line: int, d: !Doc
): void =
  if left = 0 then ()
  else let
    val top_r = stack_top_rank(stk)
  in
    if igt(top_r, 0) andalso ilt(top_r, rank) then ()
    else let
      val () = stack_pop_one(stk, regions, cur_line, d)
    in
      stack_unwind_heading_left(left - 1, stk, regions, rank, cur_line, d)
    end
  end

fun stack_unwind_heading(stk: &Buf >> _, regions: &Buf >> _, rank: int, cur_line: int, d: !Doc): void =
  stack_unwind_heading_left(airlock_nat(stack_frame_count(stk)), stk, regions, rank, cur_line, d)

fun stack_unwind_indent_left {k:nat} .<k>. (
  left: int(k), stk: &Buf >> _, regions: &Buf >> _, ind: int, cur_line: int, d: !Doc
): void =
  if left = 0 then ()
  else let
    val top_r = stack_top_rank(stk)
    val top_i = stack_top_ind(stk)
  in
    if igt(top_r, 0) orelse ilt(top_i, ind) then stack_extend_last(stk, cur_line)
    else let
      val () = stack_pop_one(stk, regions, cur_line, d)
    in
      stack_unwind_indent_left(left - 1, stk, regions, ind, cur_line, d)
    end
  end

fun stack_unwind_indent(stk: &Buf >> _, regions: &Buf >> _, ind: int, cur_line: int, d: !Doc): void =
  stack_unwind_indent_left(airlock_nat(stack_frame_count(stk)), stk, regions, ind, cur_line, d)

fun stack_drain_all_left {k:nat} .<k>. (
  left: int(k), stk: &Buf >> _, regions: &Buf >> _, nlines: int, d: !Doc
): void =
  if left = 0 then ()
  else let
    val () = stack_pop_one(stk, regions, nlines, d)
  in
    stack_drain_all_left(left - 1, stk, regions, nlines, d)
  end

fun stack_drain_all(stk: &Buf >> _, regions: &Buf >> _, nlines: int, d: !Doc): void =
  stack_drain_all_left(airlock_nat(stack_frame_count(stk)), stk, regions, nlines, d)

fun process_indented_line(
  d: !Doc, line: int, start: int, finish: int, stk: &Buf >> _, regions: &Buf >> _
): void =
  if line_is_empty(d, start, finish) then ()
  else let
    val indent = line_visual_indent(d, start, finish)
    val () = stack_unwind_indent(stk, regions, indent, line, d)
  in
    stack_push(stk, line, indent, 0, line)
  end

fun process_one_line{c:nat}(
  d: !Doc, line: int, stk: &Buf >> _, regions: &Buf >> _, delim_buf: !BufN(c), nlines: int
): void = let
  val is_delim = delim_get(delim_buf, line)
in
  if ieq(is_delim, 1) then ()
  else let
    val st = doc_line_start(d, line)
    val en = if ilt(iadd(line, 1), nlines) then doc_line_start(d, iadd(line, 1)) else doc_len(d)
    val rank = line_heading_rank(d, st, en)
  in
    if igt(rank, 0) then let
      val () = stack_unwind_heading(stk, regions, rank, line, d)
      val () = stack_push(stk, line, 0, rank, line)
    in
    end else process_indented_line(d, line, st, en, stk, regions)
  end
end

(* left = nlines - line lines remain; each step processes one. *)
fun scan_lines_left {c:nat}{k:nat} .<k>. (
  left: int(k), d: !Doc, line: int, nlines: int, stk: &Buf >> _, regions: &Buf >> _, delim_buf: !BufN(c)
): void =
  if left = 0 then ()
  else let
    val () = process_one_line(d, line, stk, regions, delim_buf, nlines)
  in
    scan_lines_left(left - 1, d, iadd(line, 1), nlines, stk, regions, delim_buf)
  end
