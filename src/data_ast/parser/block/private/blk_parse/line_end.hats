(* left = len - p bytes remain; each step consumes one, so the scan ends at len. *)
fun line_end_left{k:nat} .<k>. (left: int(k), d: !Doc, p: int): int =
  if left = 0 then p
  else let
    val b = doc_byte(d, p)
  in
    if ieq(b, CHAR_LF) then (
      if igt(p, 0) andalso ieq(doc_byte(d, isub(p, 1)), CHAR_CR) then isub(p, 1) else p
    ) else line_end_left(left - 1, d, iadd(p, 1))
  end

implement line_end(d, ls) =
  line_end_left(airlock_nat(imax(0, isub(doc_len(d), ls))), d, ls)

fun line_next_left{k:nat} .<k>. (left: int(k), d: !Doc, p: int): int =
  if left = 0 then p
  else if ieq(doc_byte(d, p), CHAR_LF) then iadd(p, 1)
  else line_next_left(left - 1, d, iadd(p, 1))

implement line_next(d, ls) =
  line_next_left(airlock_nat(imax(0, isub(doc_len(d), ls))), d, ls)

fun indent_cols_left{k:nat} .<k>. (
  left: int(k), d: !Doc, p: int, c: int, cols: &int >> _, next_p: &int >> _
): void =
  if left = 0 then (cols := c; next_p := p)
  else let
    val b = doc_byte(d, p)
  in
    if ieq(b, CHAR_SPACE) then indent_cols_left(left - 1, d, iadd(p, 1), iadd(c, 1), cols, next_p)
    else if ieq(b, CHAR_TAB) then let
      val next_c = imul(iadd(idiv(c, 4), 1), 4)
    in
      indent_cols_left(left - 1, d, iadd(p, 1), next_c, cols, next_p)
    end else (cols := c; next_p := p)
  end

implement indent_cols(d, p, le, cols, next_p) =
  indent_cols_left(airlock_nat(imax(0, isub(le, p))), d, p, 0, cols, next_p)

fun is_blank_left{k:nat} .<k>. (left: int(k), d: !Doc, p: int): bool =
  if left = 0 then true
  else let
    val b = doc_byte(d, p)
  in
    if ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB) then is_blank_left(left - 1, d, iadd(p, 1))
    else false
  end

implement is_blank(d, p, le) =
  is_blank_left(airlock_nat(imax(0, isub(le, p))), d, p)

fun stk_depth(stk: !Buf): int = idiv(buf_len(stk), 20)

(* Frame f, field g of the parser stack: word 5*f + g (frames are 20 bytes).
   The word is looked up through the table's logical length, which the owner
   type states is at most the capacity, so the access is proven with a plain
   comparison. A word outside the logical length is not on the stack: it reads
   ~1 (the value stk_top_node already reports for an empty stack) and a store
   to it is not made. *)
fun stk_word_get{c:nat}(stk: !BufN(c), word: int): int = let
  val m = bufn_len(stk)
  val [w:int] w = airlock_int(word)
in
  if w >= 0 then (if 4*w+4 <= m then bufn_get32(stk, w) else ~1) else ~1
end

fun stk_word_set{c:nat}(stk: !BufN(c), word: int, v: int): void = let
  val m = bufn_len(stk)
  val [w:int] w = airlock_int(word)
in
  if w >= 0 then (if 4*w+4 <= m then bufn_set32(stk, w, v) else ()) else ()
end

fun stk_get(stk: &Buf >> _, frame: int, fld: int): int = let
  val () = buf_index_var(stk)
  val v = stk_word_get(stk, iadd(imul(frame, 5), fld))
  val () = buf_unindex_var(stk)
in v end

fun stk_set(stk: &Buf >> _, frame: int, fld: int, v: int): void = let
  val () = buf_index_var(stk)
  val () = stk_word_set(stk, iadd(imul(frame, 5), fld), v)
  val () = buf_unindex_var(stk)
in end

fun stk_top_node(stk: &Buf >> _): int = let
  val d = stk_depth(stk)
in
  if igt(d, 0) then stk_get(stk, isub(d, 1), 0) else ~1
end

fun stk_top_last_child(stk: &Buf >> _): int = let
  val d = stk_depth(stk)
in
  if igt(d, 0) then stk_get(stk, isub(d, 1), 1) else ~1
end

fun stk_set_top_last_child(stk: &Buf >> _, c: int): void = let
  val d = stk_depth(stk)
in
  if igt(d, 0) then stk_set(stk, isub(d, 1), 1, c) else ()
end

fun add_child_node(
  d: !Doc, stk: &Buf >> _, kind: NodeKind, st: int, en: int, aux: int, flags: int
): int = let
  val parent = stk_top_node(stk)
  val prev_sib = stk_top_last_child(stk)
  val idx = doc_node_add(d, kind, st, en, parent, prev_sib, aux, flags)
  val () = if ige(idx, 0) then stk_set_top_last_child(stk, idx) else ()
in
  idx
end

fun count_char_left{k:nat} .<k>. (left: int(k), d: !Doc, p: int, ch: int, c: int): int =
  if left = 0 then c
  else if ieq(doc_byte(d, p), ch) then count_char_left(left - 1, d, iadd(p, 1), ch, iadd(c, 1))
  else c

fun count_char(d: !Doc, p: int, le: int, ch: int): int =
  count_char_left(airlock_nat(imax(0, isub(le, p))), d, p, ch, 0)

fun is_space_or_tab(b: int): bool = ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB)

fun parse_atx_heading(
  d: !Doc, stk: &Buf >> _, ls: int, le: int, p: int, hashes: int
): void = let
  val hk = heading_kind(hashes)
  val h_node = add_child_node(d, stk, hk, ls, le, hashes, 0)
in
  if ige(h_node, 0) then let
    val m_en = (if ilt(iadd(p, hashes), le) andalso is_space_or_tab(doc_byte(d, iadd(p, hashes)))
      then iadd(iadd(p, hashes), 1) else iadd(p, hashes))
    val m_node = doc_node_add(d, KMark, p, m_en, h_node, ~1, 0, 0)
    val txt_st = m_en
    val () = if ilt(txt_st, le) then let
      var sib: int = m_node
      val () = inl_parse_depth(d, h_node, txt_st, le, 0, sib)
    in
    end else ()
    val () = doc_node_close(d, h_node, le, txt_st, le)
  in
  end else ()
end

(* left bounds the bytes still to scan (len - cur); every line consumes at least
   one byte, so left reaches 0 no later than cur reaches len. *)
fun find_close_fence_left{k:nat} .<k>. (
  left: int(k), d: !Doc, cur: int, len: int, ch: int, flen: int,
  c_st: &int >> _, c_en: &int >> _
): bool =
  if left = 0 then false
  else if ige(cur, len) then false
  else let
    val le = line_end(d, cur)
    val nxt = line_next(d, cur)
    var cols: int = 0
    var p: int = cur
    val () = indent_cols(d, cur, le, cols, p)
  in
    if ile(cols, 3) andalso ige(count_char(d, p, le, ch), flen) andalso is_blank(d, iadd(p, count_char(d, p, le, ch)), le) then (
      c_st := cur; c_en := le; true
    ) else find_close_fence_left(left - 1, d, nxt, len, ch, flen, c_st, c_en)
  end

fun find_close_fence(
  d: !Doc, cur: int, len: int, ch: int, flen: int, c_st: &int >> _, c_en: &int >> _
): bool =
  find_close_fence_left(airlock_nat(imax(0, isub(len, cur))), d, cur, len, ch, flen, c_st, c_en)

(* left = le - p bytes remain; each step consumes one, so the scan ends at le. *)
fun skip_spaces_left{k:nat} .<k>. (left: int k, d: !Doc, p: int, le: int): int =
  if left = 0 then p
  else if is_space_or_tab(doc_byte(d, p)) then skip_spaces_left(left - 1, d, iadd(p, 1), le)
  else p
fun skip_spaces(d: !Doc, p: int, le: int): int = skip_spaces_left(airlock_nat(imax(0, isub(le, p))), d, p, le)

fun find_word_end_left{k:nat} .<k>. (left: int k, d: !Doc, p: int, le: int): int =
  if left = 0 then p
  else if is_space_or_tab(doc_byte(d, p)) then p
  else find_word_end_left(left - 1, d, iadd(p, 1), le)
fun find_word_end(d: !Doc, p: int, le: int): int = find_word_end_left(airlock_nat(imax(0, isub(le, p))), d, p, le)

fun code_add_children(
  d: !Doc, c_node: int, p: int, flen: int, le: int, ln_end: int,
  found: bool, c_st: int, c_en: int, code_end: int
): void = let
  val m1 = doc_node_add(d, KMark, p, iadd(p, flen), c_node, ~1, 0, 0)
  val info_st = skip_spaces(d, iadd(p, flen), le)
  val info_en = find_word_end(d, info_st, le)
  val m_last = (if igt(info_en, info_st) then doc_node_add(d, KInfo, info_st, info_en, c_node, m1, 0, 0) else m1)
  val raw_st = ln_end
  val raw_en = (if found andalso igt(c_st, 0) then isub(c_st, 1) else code_end)
  val m_last2 = (if igt(raw_en, raw_st) then doc_node_add(d, KRaw, raw_st, raw_en, c_node, m_last, 0, 0) else m_last)
  val _ = (if found then doc_node_add(d, KMark, c_st, c_en, c_node, m_last2, 0, 0) else ~1)
  val () = doc_node_close(d, c_node, code_end, raw_st, raw_en)
in
end
