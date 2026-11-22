macdef SAVED_AST_NODE_WORDS = NF_FLAGS + 1
macdef SAVED_AST_NODE_BYTES = SAVED_AST_NODE_WORDS * WORD32_BYTES

fun bsearch_resync{c,n:nat | 8*n <= c}(resync: !BufN(c), nres: int(n), target: int): int =
  if nres <= 0 then ~1
  else bsearch_resync_with_fuel(airlock_nat(MAX_REC_FUEL), resync, nres, target, 0, isub(nres, 1))

fun parse_lines_fuel_exhausted(d: !Doc, cur: int, len: int, stk: &Buf >> _): int = anth_die_int()

fun check_resync_hit{c,n:nat | 8*n <= c}(resync: !BufN(c), nres: int(n), cur: int, minpos: int, delta: int): int =
  if nres > 0 andalso ige(cur, minpos) then bsearch_resync(resync, nres, isub(cur, delta))
  else ~1

fun line_content_start(d: !Doc,start: int,finish: int): int = let
  var columns: int=0
  var position: int=start
  val ()=indent_cols(d,start,finish,columns,position)
in position end

fun parse_lines_resync_with_fuel {c,n:nat | 8*n <= c}{recfuel:nat} .<recfuel>. (
  recfuel: int(recfuel), d: !Doc, cur: int, len: int, stk: &Buf >> _,
  resync: !BufN(c), nres: int(n), delta: int, minpos: int, matched_old: &int >> _
): int =
  if recursion_fuel_available(recfuel) then (
    if ige(cur, len) then cur
    else let
      val le = line_end(d, cur)
      val nxt = line_next(d, cur)
      val p = line_content_start(d,cur,le)
    in
      if ige(p, le) then parse_lines_resync_with_fuel(recfuel - 1, d, nxt, len, stk, resync, nres, delta, minpos, matched_old)
      else let
        val hit = check_resync_hit(resync, nres, cur, minpos, delta)
      in
        if ige(hit, 0) then (matched_old := hit; cur)
        else let
          val next_pos = dispatch_line(d, stk, cur, le, nxt, len, p)
        in
          parse_lines_resync_with_fuel(recfuel - 1, d, next_pos, len, stk, resync, nres, delta, minpos, matched_old)
        end
      end
    end
  ) else parse_lines_fuel_exhausted(d, cur, len, stk)

fun resync_table_overflow(): int = anth_die_int()

(* The resync table is opened here once: its capacity must hold nres entries of
   8 bytes, then the search reads proven words. *)
fun parse_with_resync{c:nat}(
  d: !Doc, from: int, resync: !BufN(c), nres: int, delta: int, minpos: int, stk: &Buf >> _,
  matched_old: &int >> _
): int = let
  val len = doc_len(d)
  val count = airlock_nat(imax(0, nres))
in
  if bufn_capacity(resync) >= 8 * count then
    parse_lines_resync_with_fuel(airlock_nat(MAX_REC_FUEL), d, from, len, stk, resync, count, delta, minpos, matched_old)
  else resync_table_overflow()
end

implement blk_parse_until(d, from, resync, nres, delta, minpos, stk, matched_old) = let
  val () = buf_index_var(resync)
  val r = parse_with_resync(d, from, resync, nres, delta, minpos, stk, matched_old)
  val () = buf_unindex_var(resync)
in r end

implement ast_parse_all(d) = let
  val () = performance_note(PERF_AST_PARSES, 1)
  val is_md = doc_is_md(d)
in
  if is_off(is_md) then (doc_clear_nodes(d); doc_set_span(d, 0))
  else let
    val () = doc_clear_nodes(d)
    var stk = buf_make(imul(64, 20))
    var res = buf_make(AST_PARSE_ALL_RES_INITIAL_BYTES)
    var matched_old: int = ~1
    val _ = blk_parse_until(d, 0, res, 0, 0, 0, stk, matched_old)
    val () = buf_free(res)
    val () = buf_free(stk)
    val () = doc_set_span(d, doc_len(d))
  in
  end
end

(* Append one word: the buffer grows first, then the new word index is proven
   against the capacity once (airlock_word) and written through the indexed view. *)
fun buf_push32(b: &Buf >> _, v: int): void = let
  val n = buf_len(b)
  val idx = idiv(n, 4)
  val need = iadd(n, 4)
  val () = if buf_cap(b) < need then buf_resize(b, imax(16, imul(need, 2))) else ()
  val () = buf_set_len(b, need)
  val () = buf_index_var(b)
  val word = airlock_word(idx, bufn_capacity(b))
  val () = bufn_set32(b, word, v)
  val () = buf_unindex_var(b)
in
end

fun save_node_flds1(d: !Doc, dst: &Buf >> _, cur: int): void = (
  buf_push32(dst, doc_get(d, cur, 0));
  buf_push32(dst, doc_get(d, cur, 1));
  buf_push32(dst, doc_get(d, cur, 2));
  buf_push32(dst, doc_get(d, cur, 3));
  buf_push32(dst, doc_get(d, cur, 4));
  buf_push32(dst, doc_get(d, cur, 5));
  buf_push32(dst, doc_get(d, cur, 6));
  buf_push32(dst, doc_get(d, cur, 7))
)

fun save_node_flds2(d: !Doc, dst: &Buf >> _, cur: int): void = (
  buf_push32(dst, doc_get(d, cur, 8));
  buf_push32(dst, doc_get(d, cur, 9));
  buf_push32(dst, doc_get(d, cur, 10));
  buf_push32(dst, doc_get(d, cur, 11));
  buf_push32(dst, doc_get(d, cur, 12));
  buf_push32(dst, doc_get(d, cur, 13));
  buf_push32(dst, doc_get(d, cur, 14));
  buf_push32(dst, doc_get(d, cur, 15))
)

fun save_old_nodes_with_fuel {recfuel:nat} .<recfuel>. (
  recfuel: int(recfuel), d: !Doc, dst: &Buf >> _, cur: int, total: int
): void =
  if recursion_fuel_available(recfuel) then (
    if ige(cur, total) then ()
    else let
      val () = save_node_flds1(d, dst, cur)
      val () = save_node_flds2(d, dst, cur)
    in
      save_old_nodes_with_fuel(recfuel - 1, d, dst, iadd(cur, 1), total)
    end
  ) else ()

(* Saved node i of t: 16 words (SAVED_AST_NODE_WORDS = NF_FLAGS + 1) at word
   16*i. The capacity c holds all t nodes (64*t <= c), checked once where the
   saved table is opened (reparse_saved); every field read is then proven. *)
fun saved_word{c,t:nat | 64*t <= c}{i:nat | i < t}{f:nat | f < 16}(
  old_b: !BufN(c), total: int(t), i: int(i), field: int(f)
): int = bufn_get32(old_b, 16*i + field)

fun saved_node_out_of_range(): int = anth_die_int()

fun set_node_extra1{c,t:nat | 64*t <= c}{i:nat | i < t}(
  d: !Doc, old_b: !BufN(c), total: int(t), i: int(i), new_i: int, idxdelta: int
): void = let
  val dep = saved_word(old_b, total, i, NF_DEPTH)
  val col = saved_word(old_b, total, i, NF_COLLAPSED)
  val h = saved_word(old_b, total, i, NF_HEIGHT)
  val sib0 = saved_word(old_b, total, i, NF_NEXT_SIB)
  val sib = (if ige(sib0, 0) then iadd(sib0, idxdelta) else ~1)
  val fc0 = saved_word(old_b, total, i, NF_FIRST_CHILD)
  val fc = (if ige(fc0, 0) then iadd(fc0, idxdelta) else ~1)
in
  doc_set(d, new_i, NF_DEPTH, dep);
  doc_set(d, new_i, NF_COLLAPSED, col);
  doc_set(d, new_i, NF_HEIGHT, h);
  doc_set(d, new_i, NF_NEXT_SIB, sib);
  doc_set(d, new_i, NF_FIRST_CHILD, fc)
end

fun set_node_extra2{c,t:nat | 64*t <= c}{i:nat | i < t}(
  d: !Doc, old_b: !BufN(c), total: int(t), i: int(i), new_i: int, delta: int, idxdelta: int
): void = let
  val hid = saved_word(old_b, total, i, NF_HIDDEN)
  val cs0 = saved_word(old_b, total, i, NF_CSTART)
  val cs = (if ige(cs0, 0) then iadd(cs0, delta) else cs0)
  val ce0 = saved_word(old_b, total, i, NF_CEND)
  val ce = (if ige(ce0, 0) then iadd(ce0, delta) else ce0)
  val y = saved_word(old_b, total, i, NF_Y)
  val sub0 = saved_word(old_b, total, i, NF_SUBEND)
  val sub = (if ige(sub0, 0) then iadd(sub0, idxdelta) else sub0)
in
  doc_set(d, new_i, NF_HIDDEN, hid);
  doc_set(d, new_i, NF_CSTART, cs);
  doc_set(d, new_i, NF_CEND, ce);
  doc_set(d, new_i, NF_Y, y);
  doc_set(d, new_i, NF_SUBEND, sub)
end

(* doc_node_add links a node with prev_sib=-1 as its parent's first child.
   Copied records already carry complete sibling links: restore the parent's
   saved first-child link rather than letting each copied sibling replace it.
   The parent index comes from saved data: one guard, then proven. *)
fun restore_copied_parent{c,t:nat | 64*t <= c}(
  d: !Doc, old_b: !BufN(c), total: int(t), parent: int, idxdelta: int
): void =
  if ige(parent, 0) then let
    val i = airlock_int(parent)
  in
    if i < 0 then ()
    else if i >= total then let val _ = saved_node_out_of_range() in end
    else let
      val first = saved_word(old_b, total, i, NF_FIRST_CHILD)
      val shifted = if ige(first, 0) then iadd(first, idxdelta) else ~1
    in doc_set(d, iadd(parent, idxdelta), NF_FIRST_CHILD, shifted) end
  end else ()

fun copy_one_node{c,t:nat | 64*t <= c}{i:nat | i < t}(
  d: !Doc, old_b: !BufN(c), total: int(t), i: int(i), delta: int, idxdelta: int
): void = let
  val k_code = saved_word(old_b, total, i, NF_KIND)
  val k = kind_of(k_code)
  val st = iadd(saved_word(old_b, total, i, NF_START), delta)
  val en = iadd(saved_word(old_b, total, i, NF_END), delta)
  val par0 = saved_word(old_b, total, i, NF_PARENT)
  val par = (if ige(par0, 0) then iadd(par0, idxdelta) else ~1)
  val aux = saved_word(old_b, total, i, NF_AUX)
  val flg = saved_word(old_b, total, i, NF_FLAGS)
  val new_i = doc_node_add(d, k, st, en, par, ~1, aux, flg)
in
  if ige(new_i, 0) then (
    restore_copied_parent(d, old_b, total, par0, idxdelta);
    set_node_extra1(d, old_b, total, i, new_i, idxdelta);
    set_node_extra2(d, old_b, total, i, new_i, delta, idxdelta)
  ) else ()
end

fun copy_tail_nodes_with_fuel{c,t:nat | 64*t <= c}{recfuel:nat}{i:nat} .<recfuel>. (
  recfuel: int(recfuel), d: !Doc, old_b: !BufN(c), total: int(t), cur: int(i), delta: int, idxdelta: int
): void =
  if recursion_fuel_available(recfuel) then (
    if cur >= total then ()
    else let
      val () = copy_one_node(d, old_b, total, cur, delta, idxdelta)
    in
      copy_tail_nodes_with_fuel(recfuel - 1, d, old_b, total, cur + 1, delta, idxdelta)
    end
  ) else ()

fun copy_head_nodes_with_fuel{c,t:nat | 64*t <= c}{recfuel:nat}{i:nat} .<recfuel>. (
  recfuel: int(recfuel), d: !Doc, old_b: !BufN(c), total: int(t), cur: int(i), n: int
): void =
  if recursion_fuel_available(recfuel) then (
    if ige(cur, n) then ()
    else if cur >= total then let val _ = saved_node_out_of_range() in end
    else let
      val () = copy_one_node(d, old_b, total, cur, 0, 0)
    in
      copy_head_nodes_with_fuel(recfuel - 1, d, old_b, total, cur + 1, n)
    end
  ) else ()

fun find_last_top_fuel_exhausted(d: !Doc, cur: int, to_i: int, last: int): int = anth_die_int()

fun find_last_top_with_fuel {recfuel:nat} .<recfuel>. (
  recfuel: int(recfuel), d: !Doc, cur: int, to_i: int, last: int
): int =
  if recursion_fuel_available(recfuel) then (
    if ige(cur, to_i) then last
    else let
      val sub = doc_node_subend(d, cur)
      val next_i = (if igt(sub, cur) then sub else iadd(cur, 1))
    in
      find_last_top_with_fuel(recfuel - 1, d, next_i, to_i, cur)
    end
  ) else find_last_top_fuel_exhausted(d, cur, to_i, last)
