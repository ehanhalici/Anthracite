fun try_math{t,p,en:nat | p < en; en <= t}(
  d: &DocText(t) >> DocText(t), parent: int, last_sib: &int >> _, p: int(p), en: int(en), txt_st: int
): Option_vt(inl_end(p, en)) =
  if p + 1 < en then (
    if ieq(doc_byte_at(d, p + 1), CHAR_DOLLAR) then try_mathb(d, parent, last_sib, p, en, txt_st)
    else try_math_single(d, parent, last_sib, p, en, txt_st)
  ) else try_math_single(d, parent, last_sib, p, en, txt_st)

fun is_tag_char(b: int): bool =
  (ige(b, CHAR_UPPER_A) andalso ile(b, CHAR_UPPER_Z)) orelse (ige(b, CHAR_LOWER_A) andalso ile(b, CHAR_LOWER_Z)) orelse
  (ige(b, CHAR_ZERO) andalso ile(b, CHAR_NINE)) orelse ieq(b, CHAR_UNDERSCORE) orelse ieq(b, CHAR_MINUS) orelse ieq(b, CHAR_SLASH)

fun is_tag_start(b: int): bool =
  (ige(b, CHAR_UPPER_A) andalso ile(b, CHAR_UPPER_Z)) orelse (ige(b, CHAR_LOWER_A) andalso ile(b, CHAR_LOWER_Z)) orelse ieq(b, CHAR_UNDERSCORE)

(* The end of the run of tag characters from p: p <= q <= e. *)
fun scan_tag_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
  d: !DocOf(n, t), p: int(p), e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
  if p < e then (
    if is_tag_char(doc_byte_at(d, p)) then scan_tag_end_at(d, p + 1, e) else p
  ) else p

fun try_tag{t,p,en:nat | p < en; en <= t}(
  d: &DocText(t) >> DocText(t), parent: int, last_sib: &int >> _, p: int(p), en: int(en), txt_st: int, orig_st: int
): Option_vt(inl_end(p, en)) =
  if p + 1 < en then (
    if is_tag_start(doc_byte_at(d, p + 1)) then (
      if ieq(p, orig_st) orelse is_space_tab_in(d, isub(p, 1), en) then let
        val t_end = scan_tag_end_at(d, p + 2, en)
        val () = emit_text(d, parent, last_sib, txt_st, p)
        val tag = doc_node_add(d, KTag, p, t_end, parent, last_sib, 0, 0)
      in
        if ige(tag, 0) then (last_sib := tag; Some_vt(t_end)) else None_vt()
      end else None_vt()
    ) else None_vt()
  ) else None_vt()

fun is_url_char(b: int): bool =
  not(is_space_tab(b)) andalso ine(b, CHAR_LF) andalso ine(b, CHAR_CR) andalso ine(b, CHAR_LT) andalso ine(b, CHAR_GT)

(* The end of the run of URL characters from p: p <= q <= e. *)
fun scan_url_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
  d: !DocOf(n, t), p: int(p), e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
  if p < e then (
    if is_url_char(doc_byte_at(d, p)) then scan_url_end_at(d, p + 1, e) else p
  ) else p

(* The length k (7 or 8) of the "http://" / "https://" prefix at p, which fits
   in the range (p + k <= e), or None. *)
fun check_url_prefix{n,t,p,e:nat | p <= e; e <= t}(
  d: !DocOf(n, t), p: int(p), e: int(e)
): Option_vt([k:int | 7 <= k; k <= 8; p + k <= e] int(k)) =
  if p + 7 < e then (
    if is_byte_in(d, p, e, 104) andalso is_byte_in(d, p + 1, e, 116)
       andalso is_byte_in(d, p + 2, e, 116) andalso is_byte_in(d, p + 3, e, 112) then (
      if is_byte_in(d, p + 4, e, 115) andalso is_byte_in(d, p + 5, e, CHAR_COLON)
         andalso is_byte_in(d, p + 6, e, CHAR_SLASH) andalso is_byte_in(d, p + 7, e, CHAR_SLASH) then Some_vt(8)
      else if is_byte_in(d, p + 4, e, CHAR_COLON) andalso is_byte_in(d, p + 5, e, CHAR_SLASH)
         andalso is_byte_in(d, p + 6, e, CHAR_SLASH) then Some_vt(7)
      else None_vt()
    ) else None_vt()
  ) else None_vt()

fun try_bare_url{t,p,en:nat | p < en; en <= t}(
  d: &DocText(t) >> DocText(t), parent: int, last_sib: &int >> _, p: int(p), en: int(en), txt_st: int
): Option_vt(inl_end(p, en)) =
  case+ check_url_prefix(d, p, en) of
  | ~Some_vt(pre) => let
      val u_end = scan_url_end_at(d, p + pre, en)
      val () = emit_text(d, parent, last_sib, txt_st, p)
      val url = doc_node_add(d, KUrl, p, u_end, parent, last_sib, 0, FL_BARE)
    in
      if ige(url, 0) then (last_sib := url; Some_vt(u_end)) else None_vt()
    end
  | ~None_vt() => None_vt()

fun dispatch_escape{t,p,en:nat | p < en; en <= t}(
  d: &DocText(t) >> DocText(t), parent: int, last_sib: &int >> _, p: int(p), en: int(en), txt_st: int
): Option_vt(inl_end(p, en)) =
  if p + 1 < en then (
    if is_ascii_punct(doc_byte_at(d, p + 1)) then let
      val () = emit_text(d, parent, last_sib, txt_st, p)
      val esc = doc_node_add(d, KEscape, p, p + 2, parent, last_sib, 0, 0)
      val () = if ige(esc, 0) then last_sib := esc else ()
    in
      Some_vt(p + 2)
    end else None_vt()
  ) else None_vt()

(* "!": "![[" embeds, "![" is an image, anything else is plain text. *)
fun dispatch_bang{t,p,en:nat | p < en; en <= t}(
  d: &DocText(t) >> DocText(t), parent: int, last_sib: &int >> _, p: int(p), en: int(en), txt_st: int, depth: int
): Option_vt(inl_end(p, en)) =
  if p + 1 < en then (
    if ieq(doc_byte_at(d, p + 1), CHAR_LBRACKET) then (
      if p + 2 < en then (
        if ieq(doc_byte_at(d, p + 2), CHAR_LBRACKET) then try_wiki(d, parent, last_sib, p, en, txt_st, true, 3)
        else try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, true, p + 2)
      ) else try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, true, p + 2)
    ) else None_vt()
  ) else None_vt()

(* "[": "[[" is a wiki link, "[" a link. *)
fun dispatch_lbracket{t,p,en:nat | p < en; en <= t}(
  d: &DocText(t) >> DocText(t), parent: int, last_sib: &int >> _, p: int(p), en: int(en), txt_st: int, depth: int
): Option_vt(inl_end(p, en)) =
  if p + 1 < en then (
    if ieq(doc_byte_at(d, p + 1), CHAR_LBRACKET) then try_wiki(d, parent, last_sib, p, en, txt_st, false, 2)
    else try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, false, p + 1)
  ) else try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, false, p + 1)

(* A doubled delimiter (bold/strike/highlight) or, for * and _, a single one. *)
fun dispatch_delim{t,p,en:nat | p < en; en <= t}(
  d: &DocText(t) >> DocText(t), parent: int, last_sib: &int >> _, p: int(p), en: int(en), txt_st: int,
  depth: int, ch: int, k2: NodeKind, k1: NodeKind, flags: int, single_ok: bool
): Option_vt(inl_end(p, en)) =
  if p + 1 < en then (
    if ieq(doc_byte_at(d, p + 1), ch) then parse_delim2(d, parent, last_sib, p, en, txt_st, depth, ch, k2, flags)
    else if single_ok then parse_delim1(d, parent, last_sib, p, en, txt_st, depth, ch, k1, flags)
    else None_vt()
  ) else (if single_ok then parse_delim1(d, parent, last_sib, p, en, txt_st, depth, ch, k1, flags) else None_vt())

(* b is the byte at p, inside [p, en). A byte starts at most one construct, so
   the chain is a dispatch on b; a construct that declines leaves the scan one
   byte on. *)
fun dispatch_syntax{t,p,en:nat | p < en; en <= t}(
  d: &DocText(t) >> DocText(t), parent: int, last_sib: &int >> _, p: int(p), en: int(en), depth: int,
  txt_st: int, orig_st: int, b: int
): Option_vt(inl_end(p, en)) =
  if ieq(b, CHAR_BACKSLASH) then dispatch_escape(d, parent, last_sib, p, en, txt_st)
  else if ieq(b, CHAR_BACKTICK) then try_codespan(d, parent, last_sib, p, en, txt_st)
  else if ieq(b, CHAR_EXCL) then dispatch_bang(d, parent, last_sib, p, en, txt_st, depth)
  else if ieq(b, CHAR_LBRACKET) then dispatch_lbracket(d, parent, last_sib, p, en, txt_st, depth)
  else if ieq(b, CHAR_STAR) then dispatch_delim(d, parent, last_sib, p, en, txt_st, depth, 42, KBold, KItalic, 0, true)
  else if ieq(b, CHAR_UNDERSCORE) then
    dispatch_delim(d, parent, last_sib, p, en, txt_st, depth, 95, KBold, KItalic, FL_UNDERSCORE, true)
  else if ieq(b, CHAR_TILDE) then dispatch_delim(d, parent, last_sib, p, en, txt_st, depth, 126, KStrike, KStrike, 0, false)
  else if ieq(b, CHAR_EQUAL) then dispatch_delim(d, parent, last_sib, p, en, txt_st, depth, 61, KHigh, KHigh, 0, false)
  else if ieq(b, CHAR_DOLLAR) then try_math(d, parent, last_sib, p, en, txt_st)
  else if ieq(b, CHAR_HASH) then try_tag(d, parent, last_sib, p, en, txt_st, orig_st)
  else if ieq(b, 104) then try_bare_url(d, parent, last_sib, p, en, txt_st)
  else None_vt()

(* One byte or one construct per step: a construct ends strictly after p (the
   type of its result), or the scan moves one byte on, so en - p falls. *)
fun scan_inlines_at{t:nat}{p,en:nat | p <= en; en <= t} .<en-p>. (
  d: &DocText(t) >> DocText(t), parent: int, last_sib: &int >> _,
  p: int(p), en: int(en), depth: int, txt_st: int, orig_st: int
): void =
  if p < en then let
    val b = doc_byte_at(d, p)
  in
    case+ dispatch_syntax(d, parent, last_sib, p, en, depth, txt_st, orig_st, b) of
    | ~Some_vt(np) => scan_inlines_at(d, parent, last_sib, np, en, depth, np, orig_st)
    | ~None_vt() => scan_inlines_at(d, parent, last_sib, p + 1, en, depth, txt_st, orig_st)
  end else emit_text(d, parent, last_sib, txt_st, en)

fun inl_scan_depth{t,s,e:nat | s <= e; e <= t}(
  d: &DocText(t) >> DocText(t), parent: int, st: int(s), en: int(e), depth: int, last_sib: &int >> _
): void =
  if st >= en then ()
  else if ige(depth, MAX_INLINE_DEPTH) then
    emit_text(d, parent, last_sib, st, en)
  else scan_inlines_at(d, parent, last_sib, st, en, depth, st, st)

(* A block id: the block ends with "^id" (letters, digits, '-') that starts the
   block's text or follows a space or tab. Obsidian hides it when the block is
   read; here it becomes a mark, which preview hides and the caret line shows. *)
fun blockid_ws(b: int): bool =
  ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB) orelse ieq(b, CHAR_LF) orelse ieq(b, CHAR_CR)
fun blockid_byte(b: int): bool =
  (ige(b, CHAR_LOWER_A) andalso ile(b, 122)) orelse (ige(b, 65) andalso ile(b, 90))
  orelse (ige(b, CHAR_ZERO) andalso ile(b, 57)) orelse ieq(b, CHAR_MINUS)

(* The end of [s, e) without its trailing whitespace / the start of its trailing id bytes. *)
fun trail_ws_at{n,t,s,e:nat | s <= e; e <= t} .<e-s>. (d: !DocOf(n, t), s: int(s), e: int(e))
  : [r:nat | s <= r; r <= e] int(r) =
  if e > s then (if blockid_ws(doc_byte_at(d, e - 1)) then trail_ws_at(d, s, e - 1) else e) else e
fun trail_id_at{n,t,s,e:nat | s <= e; e <= t} .<e-s>. (d: !DocOf(n, t), s: int(s), e: int(e))
  : [r:nat | s <= r; r <= e] int(r) =
  if e > s then (if blockid_byte(doc_byte_at(d, e - 1)) then trail_id_at(d, s, e - 1) else e) else e

fun inl_parse_marked{t,s,c,w,e:nat | s < c; c < w; w <= e; e <= t}(
  d: &DocText(t) >> DocText(t), parent: int, st: int(s), caret: int(c), we: int(w), en: int(e), last_sib: &int >> _
): void = let
  val () = inl_scan_depth(d, parent, st, caret, 0, last_sib)
  val m = doc_node_add(d, KMark, caret, we, parent, last_sib, 0, 0)
  val () = if ige(m, 0) then last_sib := m else ()
in
  emit_text(d, parent, last_sib, we, en)
end

(* A line of block text (depth 0) may end with a block id. *)
implement inl_parse_depth(d, parent, st, en, depth, last_sib) =
  if depth <> 0 then inl_scan_depth(d, parent, st, en, depth, last_sib)
  else let
    val we = trail_ws_at(d, st, en)
    val ls = trail_id_at(d, st, we)
  in
    if ls < we then (
      if ls >= st + 2 then (
        if ieq(doc_byte_at(d, ls - 1), CHAR_CARET) then (
          if blockid_ws(doc_byte_at(d, ls - 2)) then inl_parse_marked(d, parent, st, ls - 1, we, en, last_sib)
          else inl_scan_depth(d, parent, st, en, depth, last_sib))
        else inl_scan_depth(d, parent, st, en, depth, last_sib))
      else inl_scan_depth(d, parent, st, en, depth, last_sib))
    else inl_scan_depth(d, parent, st, en, depth, last_sib)
  end

implement inl_parse(d, blk_idx, st, en) = let
  var last_sib: int = ~1
in
  inl_parse_depth(d, blk_idx, st, en, 0, last_sib)
end
