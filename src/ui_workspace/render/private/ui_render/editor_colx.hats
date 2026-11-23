staload "data_font/text/font_text_draw.sats"
staload "data_font/atlas/font_glyph.sats"
fun editor_min_left(f: !Font, r: !Rend, ox: int): int = let
  val aw = font_arrow_w(f, r)
  val pad = imax(4, idiv(font_line_h(f), 4))
  val gap = imax(6, idiv(aw, 2))
  val min_gw = iadd(imul(aw, 5), iadd(gap, iadd(aw, pad)))
  val gw = imax(UI_GUTTER_WIDTH, min_gw)
in
  iadd(ox, iadd(gw, 16))
end

fun measure_80ch_w(f: !Font, r: !Rend): int = let
  var gm: gmet = @{ax= 0, bx= 0, top= 0, bw= 0, bh= 0, x0= 0, y0= 0, ok= Off}
  val () = font_glyph(f, r, 48, gm)
  val ch_w = if igt(gm.ax, 0) then gm.ax else imax(7, idiv(font_line_h(f), 2))
in
  imax(320, imul(ch_w, 80))
end

implement editor_colw(f, r, ox, pw) = let
  val min_left = editor_min_left(f, r, ox)
  val avail = imax(1, isub(iadd(ox, pw), iadd(min_left, 16)))
  val ch80 = measure_80ch_w(f, r)
  val width = airlock_int(imin(ch80, avail))
in
  if width >= 0 then width
  else let val () = println! ("event=editor_colw status=rejected reason=negative_width width=", width) in 1 end
end

implement editor_colx(f, r, ox, pw) = let
  val min_left = editor_min_left(f, r, ox)
  val colw = editor_colw(f, r, ox, pw)
  val ideal_x = iadd(ox, idiv(isub(pw, colw), 2))
  val max_x = imax(min_left, isub(iadd(ox, pw), iadd(colw, 16)))
in
  imin(max_x, imax(min_left, ideal_x))
end

fun arrow_revealed{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix), y: int, lh: int, hovy: int, viewmode: ViewMode): bool =
  if not(is_view_read(viewmode)) then true
  else if ige(hovy, y) andalso ilt(hovy, iadd(y, lh)) then true
  else ieq(doc_line_of(d, doc_caret(d)), doc_line_of(d, doc_node_start_at(d, i)))

fun draw_arrow{nD1,tD1:nat}{ix:nat | ix < nD1}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), i: int(ix), k: NodeKind, colx: int, y: int, lh: int, hovy: int, viewmode: ViewMode): void =
  if doc_is_foldable(d, i) andalso arrow_revealed(d, i, y, lh, hovy, viewmode) then let
    val folded = doc_node_collapsed_at(d, i)
    val arr = if is_on(folded) then ">" else "v"
    val acol = if is_on(folded) then col_accent_hi() else col_muted()
    val ax = arrow_pos_x(f, r, colx)
    val () = draw_s(f, r, ax, y, arr, acol)
  in
  end else ()


fun pen_unpack_line(pl: int): int =
  if pl < 0 then ~1 else idiv(pl, 256)

fun pen_unpack_row(pl: int): int =
  if pl < 0 then 0 else imod(pl, 256)

fun pen_pack(line: int, row: int): int =
  if line < 0 then ~1 else iadd(imul(line, 256), imin(255, row))

fun pen_inc_row(pl: int): int =
  if pl < 0 then 0 else iadd(pl, 1)

fun scan_word_end_m{nD1,tD1:nat} {p,e:int | p <= e} .<e - p>. (d: !DocOf(nD1, tD1), p: int(p), e: int(e)): int =
  if p < e then (
    if doc_byte_is(d, p, CHAR_SPACE) then iadd(p, 1)
    else scan_word_end_m(d, p + 1, e)
  ) else e

fun scan_word_end{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int): int = let
  val sp = airlock_int(p)
  val se = airlock_int(en)
in
  if sp <= se then scan_word_end_m(d, sp, se) else en
end

fun visual_chunk_long{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), i0: int, w_end: int, max_w: int, scratch: &Buf >> _): int = let
  val width = visual_measure_w(d, i0, w_end, f, r, scratch)
in
  if igt(width, max_w) then
    visual_fit_prefix(d, i0, i0, w_end, max_w, f, r, scratch)
  else w_end
end

fun visual_chunk_end{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), i0: int, j: int, scratch: &Buf >> _): int = let
  val w_end = scan_word_end(d, i0, j)
  val wc = doc_get_wrap(d)
  val safe_wc = if igt(wc, 0) then wc else 80
  val max_w = imul(safe_wc, UI_WRAP_CELL_WIDTH)
in
  visual_chunk_long(f, r, d, i0, w_end, max_w, scratch)
end

fun visual_should_wrap{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), i0: int, kend: int, colx: int, pen_x: int, scratch: &Buf >> _): bool = let
  val scap = buf_cap(scratch)
  val n = doc_slice_buf(d, i0, kend, scratch, scap)
  val tw = if igt(n, 0) then font_width_buf(f, r, scratch, n) else 0
  val wc = doc_get_wrap(d)
  val max_w = if wc > 0 then imul(wc, UI_WRAP_CELL_WIDTH) else 720
  val max_x = iadd(colx, max_w)
in
  igt(pen_x, colx) andalso igt(iadd(pen_x, tw), max_x)
end

fun view_run_adv{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), i0: int, j: int, colx: int, oy: int, scroll: int, lh: int, ph: int, c: uint, scratch: &Buf >> _, pen_x: &int >> _, pen_line: &int >> _): int = let
  val scap = buf_cap(scratch)
  val cur_line = doc_line_of(d, i0)
  val pl_line = pen_unpack_line(pen_line)
  val () = if ine(cur_line, pl_line) then let
    val bx = line_base_pos(f, r, d, cur_line, colx, scratch)
  in
    pen_line := pen_pack(cur_line, 0); pen_x := bx
  end else ()
  val row = pen_unpack_row(pen_line)
  val yy = isub(iadd(oy, iadd(doc_line_y(d, cur_line), imul(row, lh))), scroll)
  val n = doc_slice_buf(d, i0, j, scratch, scap)
in
  if igt(n, 0) then (
    if ilt(iadd(yy, lh), oy) orelse igt(yy, iadd(oy, ph)) then
      font_width_buf(f, r, scratch, n)
    else
      font_draw_buf(f, r, pen_x, yy, scratch, n, c)
  ) else 0
end

fun view_newline_adv{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), i0: int, colx: int, scratch: &Buf >> _, pen_x: &int >> _, pen_line: &int >> _): void = let
  val cur_line = doc_line_of(d, i0)
  val next_line = iadd(cur_line, 1)
  val bx = (if ilt(next_line, doc_nlines(d)) then line_base_pos(f, r, d, next_line, colx, scratch) else colx)
  val () = pen_x := bx
  val () = pen_line := pen_pack(next_line, 0)
in
end

fun view_slice_step{nD1,tD1:nat}(
  f: !Font, r: !Rend, d: !DocOf(nD1, tD1), i0: int, kend: int, j: int,
  colx: int, oy: int, scroll: int, lh: int, ph: int, c: uint,
  scratch: &Buf >> _, pen_x: &int >> _, pen_line: &int >> _
): int = let
  val wrap = visual_should_wrap(f, r, d, i0, kend, colx, pen_x, scratch)
  val () = if wrap then let
    val cur_line = doc_line_of(d, i0)
    val bx = line_base_pos(f, r, d, cur_line, colx, scratch)
  in
    pen_x := bx; pen_line := pen_inc_row(pen_line)
  end else ()
  val adv = view_run_adv(f, r, d, i0, kend, colx, oy, scroll, lh, ph, c, scratch, pen_x, pen_line)
  val () = pen_x := iadd(pen_x, adv)
  val is_mid = ilt(kend, j) andalso not(doc_byte_is(d, isub(kend, 1), CHAR_SPACE))
in
  if is_mid then let
    val cur_line = doc_line_of(d, i0)
    val row = pen_unpack_row(pen_line)
    val yy = isub(iadd(oy, iadd(doc_line_y(d, cur_line), imul(row, lh))), scroll)
    val () = draw_wrap_arrow(f, r, pen_x, yy, col_muted())
    val bx = line_base_pos(f, r, d, cur_line, colx, scratch)
    val () = pen_x := bx
    val () = pen_line := pen_inc_row(pen_line)
  in adv end else adv
end

fun draw_rtl_view_slice{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),start: int,finish: int,colx: int,oy: int,scroll: int,
  line_height: int,slice_bytes: int,scratch: &Buf >> _,pen_x: &int >> _,pen_line: &int >> _): int = let
  val line=doc_line_of(d,start)
  val max_width=imul(doc_get_wrap(d),UI_WRAP_CELL_WIDTH)
  val text_width=font_width_buf(f,r,scratch,slice_bytes)
  val rows=plain_px_count(f,r,d,start,finish,max_width,scratch,0)
  val y=isub(iadd(oy,doc_line_y(d,line)),scroll)
  val ()=plain_px_draw(f,r,d,start,finish,colx,y,line_height,max_width,0,scratch)
  val ()=pen_line := pen_pack(line,rows)
  val ()=pen_x := iadd(colx,max_width)
in text_width end

fun draw_view_slice{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), a: int, b: int, colx: int, oy: int, scroll: int, lh: int, ph: int, c: uint, scratch: &Buf >> _, pen_x: &int >> _, pen_line: &int >> _): int =
  if visual_layout_refresh(f,r,d) then visual_draw_slice(f,r,d,a,b,colx,oy,scroll,lh,ph,c,scratch) else 0

fun heading_scale(k: NodeKind, snum: &int >> _, sden: &int >> _): void =
  if is_kind(k, KH1) then (snum := 7; sden := 4)
  else if is_kind(k, KH2) then (snum := 3; sden := 2)
  else if is_kind(k, KH3) then (snum := 5; sden := 4)
  else if is_kind(k, KH4) then (snum := 23; sden := 20)
  else if is_kind(k, KH5) then (snum := 11; sden := 10)
  else (snum := 1; sden := 1)


fun skip_hash_m{nD1,tD1:nat} {p,e:int | p <= e} .<e - p>. (d: !DocOf(nD1, tD1), st: int(p), b: int(e)): int =
  if st < b then (
    if doc_byte_is(d, st, CHAR_HASH) then skip_hash_m(d, st + 1, b) else st
  ) else b

fun skip_hash{nD1,tD1:nat}(d: !DocOf(nD1, tD1), st: int, b: int): int = let
  val sp = airlock_int(st)
  val se = airlock_int(b)
in
  if sp <= se then skip_hash_m(d, sp, se) else st
end

fun skip_gap_m{nD1,tD1:nat} {p,e:int | p <= e} .<e - p>. (d: !DocOf(nD1, tD1), st: int(p), b: int(e)): int =
  if st < b then (
    if doc_byte_is(d, st, CHAR_SPACE) orelse doc_byte_is(d, st, CHAR_TAB) then skip_gap_m(d, st + 1, b) else st
  ) else b

fun skip_gap{nD1,tD1:nat}(d: !DocOf(nD1, tD1), st: int, b: int): int = let
  val sp = airlock_int(st)
  val se = airlock_int(b)
in
  if sp <= se then skip_gap_m(d, sp, se) else st
end

fun trim_tail_m{nD1,tD1:nat} {e,s:int | s <= e} .<e - s>. (d: !DocOf(nD1, tD1), en: int(e), st: int(s)): int =
  if en > st then (
    if doc_byte_is(d, isub(en, 1), CHAR_LF) orelse doc_byte_is(d, isub(en, 1), CHAR_CR) then trim_tail_m(d, en - 1, st) else en
  ) else en

fun trim_tail{nD1,tD1:nat}(d: !DocOf(nD1, tD1), en: int, st: int): int = let
  val se = airlock_int(en)
  val ss = airlock_int(st)
in
  if ss <= se then trim_tail_m(d, se, ss) else en
end
