fun try_math{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, last_sib: &int >> _, p: int, en: int, txt_st: int
): int =
  if is_byte_in(d, iadd(p, 1), en, CHAR_DOLLAR)
  then try_mathb(d, parent, last_sib, p, en, txt_st)
  else try_math_single(d, parent, last_sib, p, en, txt_st)

fun is_tag_char(b: int): bool =
  (ige(b, CHAR_UPPER_A) andalso ile(b, CHAR_UPPER_Z)) orelse (ige(b, CHAR_LOWER_A) andalso ile(b, CHAR_LOWER_Z)) orelse
  (ige(b, CHAR_ZERO) andalso ile(b, CHAR_NINE)) orelse ieq(b, CHAR_UNDERSCORE) orelse ieq(b, CHAR_MINUS) orelse ieq(b, CHAR_SLASH)

fun is_tag_start(b: int): bool =
  (ige(b, CHAR_UPPER_A) andalso ile(b, CHAR_UPPER_Z)) orelse (ige(b, CHAR_LOWER_A) andalso ile(b, CHAR_LOWER_Z)) orelse ieq(b, CHAR_UNDERSCORE)

fun scan_tag_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (d: !DocOf(n, t), p: int(p), e: int(e)): int =
  if p < e then (
    if is_tag_char(doc_byte_at(d, p)) then scan_tag_end_at(d, p + 1, e) else p
  ) else p

fun scan_tag_end{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int): int = let
  val @(p0, e0) = text_span(d, p, en)
in
  scan_tag_end_at(d, p0, e0)
end

fun is_tag_start_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int): bool =
  case+ doc_byte_in(d, i, e) of
  | ~Some_vt(b) => is_tag_start(b)
  | ~None_vt() => false

fun try_tag{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, last_sib: &int >> _, p: int, en: int, txt_st: int, orig_st: int
): int =
  if is_tag_start_in(d, iadd(p, 1), en) andalso (
    ieq(p, orig_st) orelse is_space_tab_in(d, isub(p, 1), en)
  ) then let
    val t_end = scan_tag_end(d, iadd(p, 2), en)
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val tag = doc_node_add(d, KTag, p, t_end, parent, last_sib, 0, 0)
  in
    if ige(tag, 0) then (last_sib := tag; t_end) else ~1
  end else ~1

fun is_url_char(b: int): bool =
  not(is_space_tab(b)) andalso ine(b, CHAR_LF) andalso ine(b, CHAR_CR) andalso ine(b, CHAR_LT) andalso ine(b, CHAR_GT)

fun scan_url_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (d: !DocOf(n, t), p: int(p), e: int(e)): int =
  if p < e then (
    if is_url_char(doc_byte_at(d, p)) then scan_url_end_at(d, p + 1, e) else p
  ) else p

fun scan_url_end{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int): int = let
  val @(p0, e0) = text_span(d, p, en)
in
  scan_url_end_at(d, p0, e0)
end

fun check_url_prefix{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int): int =
  if ilt(iadd(p, 7), en) andalso is_byte_in(d, p, en, 104) andalso is_byte_in(d, iadd(p, 1), en, 116)
     andalso is_byte_in(d, iadd(p, 2), en, 116) andalso is_byte_in(d, iadd(p, 3), en, 112) then (
    if is_byte_in(d, iadd(p, 4), en, 115) andalso is_byte_in(d, iadd(p, 5), en, CHAR_COLON)
       andalso is_byte_in(d, iadd(p, 6), en, CHAR_SLASH) andalso is_byte_in(d, iadd(p, 7), en, CHAR_SLASH) then 8
    else if is_byte_in(d, iadd(p, 4), en, CHAR_COLON) andalso is_byte_in(d, iadd(p, 5), en, CHAR_SLASH)
       andalso is_byte_in(d, iadd(p, 6), en, CHAR_SLASH) then 7
    else 0
  ) else 0

fun try_bare_url{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, last_sib: &int >> _, p: int, en: int, txt_st: int
): int = let
  val pre = check_url_prefix(d, p, en)
in
  if igt(pre, 0) then let
    val u_end = scan_url_end(d, iadd(p, pre), en)
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val url = doc_node_add(d, KUrl, p, u_end, parent, last_sib, 0, FL_BARE)
  in
    if ige(url, 0) then (last_sib := url; u_end) else ~1
  end else ~1
end

fun dispatch_punct1{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, last_sib: &int >> _, p: int, en: int, txt_st: int, depth: int, b: int
): int =
  if ieq(b, CHAR_BACKSLASH) andalso is_punct_in(d, iadd(p, 1), en) then let
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val esc = doc_node_add(d, KEscape, p, iadd(p, 2), parent, last_sib, 0, 0)
    val () = if ige(esc, 0) then last_sib := esc else ()
  in
    iadd(p, 2)
  end
  else if ieq(b, CHAR_BACKTICK) then try_codespan(d, parent, last_sib, p, en, txt_st)
  else if ieq(b, CHAR_EXCL) andalso is_byte_in(d, iadd(p, 1), en, CHAR_LBRACKET)
          andalso is_byte_in(d, iadd(p, 2), en, CHAR_LBRACKET) then
    try_wiki(d, parent, last_sib, p, en, txt_st, true)
  else if ieq(b, CHAR_LBRACKET) andalso is_byte_in(d, iadd(p, 1), en, CHAR_LBRACKET) then
    try_wiki(d, parent, last_sib, p, en, txt_st, false)
  else if ieq(b, CHAR_EXCL) andalso is_byte_in(d, iadd(p, 1), en, CHAR_LBRACKET) then
    try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, true)
  else if ieq(b, CHAR_LBRACKET) then
    try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, false)
  else ~1

fun dispatch_punct2{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, last_sib: &int >> _, p: int, en: int, txt_st: int, orig_st: int, depth: int, b: int
): int =
  if ieq(b, CHAR_STAR) then (
    if is_byte_in(d, iadd(p, 1), en, CHAR_STAR)
    then parse_delim2(d, parent, last_sib, p, en, txt_st, depth, 42, KBold, 0)
    else parse_delim1(d, parent, last_sib, p, en, txt_st, depth, 42, KItalic, 0)
  )
  else if ieq(b, CHAR_UNDERSCORE) then (
    if is_byte_in(d, iadd(p, 1), en, CHAR_UNDERSCORE)
    then parse_delim2(d, parent, last_sib, p, en, txt_st, depth, 95, KBold, FL_UNDERSCORE)
    else parse_delim1(d, parent, last_sib, p, en, txt_st, depth, 95, KItalic, FL_UNDERSCORE)
  )
  else if ieq(b, CHAR_TILDE) andalso is_byte_in(d, iadd(p, 1), en, CHAR_TILDE) then
    parse_delim2(d, parent, last_sib, p, en, txt_st, depth, 126, KStrike, 0)
  else if ieq(b, CHAR_EQUAL) andalso is_byte_in(d, iadd(p, 1), en, CHAR_EQUAL) then
    parse_delim2(d, parent, last_sib, p, en, txt_st, depth, 61, KHigh, 0)
  else if ieq(b, CHAR_DOLLAR) then try_math(d, parent, last_sib, p, en, txt_st)
  else if ieq(b, CHAR_HASH) then try_tag(d, parent, last_sib, p, en, txt_st, orig_st)
  else if ieq(b, 104) then try_bare_url(d, parent, last_sib, p, en, txt_st)
  else ~1

(* b is the byte at p, a position inside [p, en) (the scan read it). *)
fun dispatch_syntax{tD1:nat}(
  d: &DocText(tD1) >> DocText(tD1), parent: int, last_sib: &int >> _, p: int, en: int, depth: int, txt_st: int, orig_st: int, b: int
): int = let
  val r1 = dispatch_punct1(d, parent, last_sib, p, en, txt_st, depth, b)
in
  if igt(r1, 0) then r1
  else dispatch_punct2(d, parent, last_sib, p, en, txt_st, orig_st, depth, b)
end

(* One byte or one construct per step: the construct ends strictly after p, or
   the scan moves one byte on, so en - p falls. A construct that ends past the
   range ends the scan and records why. *)
fun scan_inlines_at{t:nat}{p,en:nat | p <= en; en <= t} .<en-p>. (
  d: &DocText(t) >> DocText(t), parent: int, last_sib: &int >> _,
  p: int(p), en: int(en), depth: int, txt_st: int, orig_st: int
): void =
  if p < en then let
    val b = doc_byte_at(d, p)
    val [np:int] np = airlock_int(dispatch_syntax(d, parent, last_sib, p, en, depth, txt_st, orig_st, b))
  in
    if np > p then (
      if np <= en then scan_inlines_at(d, parent, last_sib, np, en, depth, np, orig_st)
      else doc_parse_reject(d, PARSE_TEXT_RANGE)
    ) else scan_inlines_at(d, parent, last_sib, p + 1, en, depth, txt_st, orig_st)
  end else emit_text(d, parent, last_sib, txt_st, en)

implement inl_parse_depth(d, parent, st, en, depth, last_sib) =
  if ige(st, en) then ()
  else if ige(depth, MAX_INLINE_DEPTH) then
    emit_text(d, parent, last_sib, st, en)
  else let
    val @(p0, e0) = text_span(d, st, en)
  in
    scan_inlines_at(d, parent, last_sib, p0, e0, depth, st, st)
  end

implement inl_parse(d, blk_idx, st, en) = let
  var last_sib: int = ~1
in
  inl_parse_depth(d, blk_idx, st, en, 0, last_sib)
end
