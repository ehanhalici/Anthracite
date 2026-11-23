fun is_space_tab(b: int): bool = ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB)

fun is_ascii_punct(b: int): bool =
  (ige(b, CHAR_EXCL) andalso ile(b, CHAR_SLASH)) orelse
  (ige(b, CHAR_COLON) andalso ile(b, CHAR_AT)) orelse
  (ige(b, CHAR_LBRACKET) andalso ile(b, CHAR_BACKTICK)) orelse
  (ige(b, CHAR_LBRACE) andalso ile(b, CHAR_TILDE))

fun emit_text{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, last_sib: &int >> _, st: int, en: int
): void =
  if igt(en, st) then let
    val node = doc_node_add(d, KText, st, en, parent, last_sib, 0, 0)
  in
    if ige(node, 0) then last_sib := node else ()
  end else ()

(* Every scan below runs over a text range [p, e) with p <= e <= t as static
   indices, parsed once by text_span; a byte read is under p < e <= t. *)

(* Is the byte at i, inside the range [0, e), the byte ch / a space or tab? *)
fun is_byte_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int, ch: int): bool =
  case+ doc_byte_in(d, i, e) of
  | ~Some_vt(b) => ieq(b, ch)
  | ~None_vt() => false

fun is_space_tab_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int): bool =
  case+ doc_byte_in(d, i, e) of
  | ~Some_vt(b) => is_space_tab(b)
  | ~None_vt() => false

fun is_punct_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int): bool =
  case+ doc_byte_in(d, i, e) of
  | ~Some_vt(b) => is_ascii_punct(b)
  | ~None_vt() => false

(* The first byte ch in [p, e), or ~1. *)
fun find_char_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (d: !DocOf(n, t), p: int(p), e: int(e), ch: int): int =
  if p < e then (
    if ieq(doc_byte_at(d, p), ch) then p else find_char_at(d, p + 1, e, ch)
  ) else ~1

fun find_char{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int, ch: int): int = let
  val @(p0, e0) = text_span(d, p, en)
in
  find_char_at(d, p0, e0, ch)
end

(* The first pair b1 b2 in [p, e), or ~1: a pair needs two bytes. *)
fun find_pair_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (d: !DocOf(n, t), p: int(p), e: int(e), b1: int, b2: int): int =
  if p + 1 < e then (
    if ieq(doc_byte_at(d, p), b1) andalso ieq(doc_byte_at(d, p + 1), b2) then p
    else find_pair_at(d, p + 1, e, b1, b2)
  ) else ~1

fun find_pair{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int, b1: int, b2: int): int = let
  val @(p0, e0) = text_span(d, p, en)
in
  find_pair_at(d, p0, e0, b1, b2)
end

(* The end of the run of ch starting at p. *)
fun run_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
  d: !DocOf(n, t), p: int(p), e: int(e), ch: int
): [q:nat | p <= q; q <= e] int(q) =
  if p < e then (
    if ieq(doc_byte_at(d, p), ch) then run_end_at(d, p + 1, e, ch) else p
  ) else p

fun count_char_run{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int, ch: int): int = let
  val @(p0, e0) = text_span(d, p, en)
in
  isub(run_end_at(d, p0, e0, ch), p0)
end

(* The first backtick run of exactly n in [p, e), or ~1: a run of c >= 1 is
   skipped whole, and p + 1 is the least step, so e - p falls. *)
fun find_bt_run_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (d: !DocOf(n, t), p: int(p), e: int(e), len: int): int =
  if p < e then (
    if ieq(doc_byte_at(d, p), CHAR_BACKTICK) then let
      val q = run_end_at(d, p, e, CHAR_BACKTICK)
    in
      if ieq(isub(q, p), len) then p
      else if q > p then find_bt_run_at(d, q, e, len)
      else find_bt_run_at(d, p + 1, e, len)
    end else find_bt_run_at(d, p + 1, e, len)
  ) else ~1

fun find_bt_run{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int, n: int): int = let
  val @(p0, e0) = text_span(d, p, en)
in
  find_bt_run_at(d, p0, e0, n)
end

fun codespan_unclosed{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, last_sib: &int >> _, p: int, en: int, txt_st: int, n: int
): int = let
  val () = emit_text(d, parent, last_sib, txt_st, p)
  val cs = doc_node_add(d, KCodeSpan, p, en, parent, last_sib, 0, FL_ERROR)
in
  if ige(cs, 0) then let
    val m1 = doc_node_add(d, KMark, p, iadd(p, n), cs, ~1, 0, FL_ERROR)
    val raw = (if igt(en, iadd(p, n)) then doc_node_add(d, KRaw, iadd(p, n), en, cs, m1, 0, FL_ERROR) else m1)
    val () = doc_node_close(d, cs, en, iadd(p, n), en)
    val () = last_sib := cs
  in
    en
  end else ~1
end

fun try_codespan{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, last_sib: &int >> _, p: int, en: int, txt_st: int
): int = let
  val n = count_char_run(d, p, en, 96)
  val c_pos = find_bt_run(d, iadd(p, n), en, n)
in
  if igt(c_pos, 0) then let
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val span_end = iadd(c_pos, n)
    val cs = doc_node_add(d, KCodeSpan, p, span_end, parent, last_sib, 0, FL_CLOSED)
  in
    if ige(cs, 0) then let
      val m1 = doc_node_add(d, KMark, p, iadd(p, n), cs, ~1, 0, 0)
      val raw = (if igt(c_pos, iadd(p, n)) then doc_node_add(d, KRaw, iadd(p, n), c_pos, cs, m1, 0, 0) else m1)
      val _ = doc_node_add(d, KMark, c_pos, span_end, cs, raw, 0, 0)
      val () = doc_node_close(d, cs, span_end, iadd(p, n), c_pos)
      val () = last_sib := cs
    in
      span_end
    end else ~1
  end else if igt(en, iadd(p, n)) then codespan_unclosed(d, parent, last_sib, p, en, txt_st, n)
  else ~1
end

fun wiki_add_anchor{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), wiki_node: int, m_prev: int, hash: int, en: int, hide_flag: int
): int = let
  val is_block = is_byte_in(d, iadd(hash, 1), en, CHAR_CARET)
  val ak = (if is_block then KWikiBlock else KWikiHeading)
in
  doc_node_add(d, ak, hash, en, wiki_node, m_prev, 0, hide_flag)
end

fun wiki_add_target{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), wiki_node: int, m_prev: int, st: int, en: int, hide_flag: int
): int = let
  val hash = find_char(d, st, en, 35)
in
  if ige(hash, st) then let
    val t = (if igt(hash, st) then doc_node_add(d, KWikiTarget, st, hash, wiki_node, m_prev, 0, hide_flag) else m_prev)
  in
    wiki_add_anchor(d, wiki_node, t, hash, en, hide_flag)
  end else doc_node_add(d, KWikiTarget, st, en, wiki_node, m_prev, 0, hide_flag)
end

fun wiki_add_parts{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), wiki_node: int, m1: int, st: int, en: int, pipe: int
): int =
  if ige(pipe, st) then let
    val t = wiki_add_target(d, wiki_node, m1, st, pipe, FL_READ_HIDDEN)
    val m_mid = doc_node_add(d, KMark, pipe, iadd(pipe, 1), wiki_node, t, 0, 0)
    val al = doc_node_add(d, KWikiAlias, iadd(pipe, 1), en, wiki_node, m_mid, 0, 0)
  in
    al
  end else wiki_add_target(d, wiki_node, m1, st, en, 0)

fun doc_to_lower(c: int): int =
  if c >= 65 andalso c <= 90 then iadd(c, 32) else c

(* Is the byte at i, inside the range [0, e), the byte c after lower-casing? *)
fun lower_is_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int, c: int): bool =
  case+ doc_byte_in(d, i, e) of
  | ~Some_vt(b) => ieq(doc_to_lower(b), c)
  | ~None_vt() => false

fun doc_ends_ext4{nD1,tD1:nat}(d: !DocOf(nD1, tD1), en: int, c1: int, c2: int, c3: int, c4: int): bool =
  lower_is_in(d, isub(en, 4), en, c1) andalso lower_is_in(d, isub(en, 3), en, c2) andalso
  lower_is_in(d, isub(en, 2), en, c3) andalso lower_is_in(d, isub(en, 1), en, c4)

fun doc_is_image_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1), st: int, en: int): bool =
  if isub(en, st) >= 4 andalso (
    doc_ends_ext4(d, en, 46, 112, 110, 103) orelse
    doc_ends_ext4(d, en, 46, 106, 112, 103) orelse
    doc_ends_ext4(d, en, 46, 98, 109, 112)  orelse
    doc_ends_ext4(d, en, 46, 119, 101, 98)
  ) then true
  else if isub(en, st) >= 5 andalso lower_is_in(d, isub(en, 5), en, 46)
       andalso doc_ends_ext4(d, en, 106, 112, 101, 103) then true
  else false

fun wiki_attach_children{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), w_node: int, p: int, inner_st: int, c_pos: int, w_end: int, pipe: int
): void = let
  val m1 = doc_node_add(d, KMark, p, inner_st, w_node, ~1, 0, 0)
  val last_ch = wiki_add_parts(d, w_node, m1, inner_st, c_pos, pipe)
  val _ = doc_node_add(d, KMark, c_pos, w_end, w_node, last_ch, 0, 0)
  val () = doc_node_close(d, w_node, w_end, inner_st, c_pos)
in
end

fun wiki_node_kind{nD1,tD1:nat}(is_embed: bool, d: !DocOf(nD1, tD1), st: int, en: int): NodeKind =
  if is_embed andalso doc_is_image_target(d, st, en) then KImage
  else (if is_embed then KEmbed else KWiki)

fun wiki_unclosed{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, last_sib: &int >> _, p: int, en: int, txt_st: int, is_embed: bool
): int = let
  val () = emit_text(d, parent, last_sib, txt_st, p)
  val mlen = (if is_embed then 3 else 2)
  val k = (if is_embed then KEmbed else KWiki)
  val w_node = doc_node_add(d, k, p, en, parent, last_sib, 0, FL_ERROR)
in
  if ige(w_node, 0) then let
    val m1 = doc_node_add(d, KMark, p, iadd(p, mlen), w_node, ~1, 0, FL_ERROR)
    val raw = (if igt(en, iadd(p, mlen)) then doc_node_add(d, KRaw, iadd(p, mlen), en, w_node, m1, 0, FL_ERROR) else m1)
    val () = doc_node_close(d, w_node, en, iadd(p, mlen), en)
    val () = last_sib := w_node
  in
    en
  end else ~1
end
