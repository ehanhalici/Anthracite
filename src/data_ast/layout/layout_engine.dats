#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "airlock.sats"
staload "mem.sats"
staload "core_runtime/performance.sats"
staload "flag.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/layout/layout_internal.sats"
staload "data_ast/layout/doc_visual.sats"
macdef MATH_BLOCK_PADDING_PIXELS = 12
implement doc_math_block_height(lh) = iadd(lh,MATH_BLOCK_PADDING_PIXELS)



fun line_source_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int, wc: int): int = let
  val nlines = doc_nlines(d)
  val st = doc_line_start(d, line)
  val en = if iadd(line, 1) < nlines then doc_line_start(d, iadd(line, 1)) else doc_text_len(d)
  val raw_len = isub(en, st)
  val ends_lf =
    if igt(raw_len, 0) then (
      case+ text_ix(doc_text_len(d), isub(en, 1)) of
      | ~Some_vt(p) => ieq(doc_byte_at(d, p), CHAR_LF)
      | ~None_vt() => false
    ) else false
  val llen = (if ends_lf then isub(raw_len, 1) else raw_len) : int
  val cols = doc_codepoints(d, st, iadd(st, llen))
  val actual=doc_visual_line_rows(d,line)
in if igt(actual,0) then actual else if wc > 0 andalso igt(cols,wc) then idiv(iadd(cols,isub(wc,1)),wc) else 1 end

fun line_heading_extra(k: NodeKind, lh: int): int =
  if is_kind(k, KH1) then iadd(idiv(imul(lh, 3), 4), 24)
  else if is_kind(k, KH2) then iadd(idiv(lh, 2), 18)
  else if is_kind(k, KH3) then iadd(idiv(lh, 4), 14)
  else if is_kind(k, KH4) then 12
  else if is_kind(k, KH5) then 8
  else 0

(* The cursor walks forward over the n nodes: each step is a proven index. *)
fun advance_node_cursor_at{n,t:nat}{i:nat | i <= n} .<n-i>. (
  d: !DocOf(n, t), n: int(n), i: int(i), st: int
): int =
  if i >= n then n
  else if doc_node_start_at(d, i) < st then advance_node_cursor_at(d, n, i + 1, st)
  else i

fun advance_node_cursor{n,t:nat}(d: !DocOf(n, t), n: int(n), cur: int, st: int): int =
  case+ node_ix(n, cur) of
  | ~None_vt() => n
  | ~Some_vt(c) => advance_node_cursor_at(d, n, c, st)

fun line_scan_extras_at{n,t:nat}{i:nat | i <= n} .<n-i>. (
  d: !DocOf(n, t), n: int(n), i: int(i), st: int, en: int, lh: int, is_read: int, acc_w: int, acc_h: int
): @(int, int) =
  if i >= n then @(acc_w, acc_h)
  else let
    val ns = doc_node_start_at(d, i)
  in
    if ns >= en then @(acc_w, acc_h)
    else let
      val k = doc_node_kind_at(d, i)
      val h = doc_node_height_at(d, i)
      val is_widget = is_kind(k, KImage) orelse is_kind(k, KEmbed) orelse is_kind(k, KMathb)
      val wh = if is_kind(k, KMathb) andalso ieq(h, 0) then doc_math_block_height(lh) else h
      val use_w = if is_off(doc_node_hidden_at(d, i)) andalso is_widget andalso igt(wh, acc_w) then wh else acc_w
      val ex = if ieq(is_read, 1) then line_heading_extra(k, lh) else 0
      val use_h = imax(acc_h, ex)
    in
      line_scan_extras_at(d, n, i + 1, st, en, lh, is_read, use_w, use_h)
    end
  end

fun line_scan_extras{n,t:nat}(
  d: !DocOf(n, t), n: int(n), i: int, st: int, en: int, lh: int, is_read: int
): @(int, int) =
  case+ node_ix(n, i) of
  | ~None_vt() => @(0, 0)
  | ~Some_vt(c) => line_scan_extras_at(d, n, c, st, en, lh, is_read, 0, 0)

(* Does a node starting in [st, en) carry FL_LINE_HIDDEN (a fence, a setext underline,
   a comment or math block line, a standalone block id)? The read view gives
   such a line no height. *)
fun line_hidden_scan{n,t:nat}{i:nat | i <= n} .<n-i>. (
  d: !DocOf(n, t), n: int(n), i: int(i), en: int
): bool =
  if i >= n then false
  else if doc_node_start_at(d, i) >= en then false
  else if ine(anth_iand(doc_node_flags_at(d, i), FL_LINE_HIDDEN), 0) then true
  else line_hidden_scan(d, n, i + 1, en)

fun line_hidden_flag{n,t:nat}(d: !DocOf(n, t), n: int(n), i: int, en: int): bool =
  case+ node_ix(n, i) of
  | ~None_vt() => false
  | ~Some_vt(c) => line_hidden_scan(d, n, c, en)

fun line_calc_step{n,t:nat}(d: !DocOf(n, t), line: int, nn: int(n), lh: int, is_read: int, wc: int, cur: &int >> _): int = let
  val hid = doc_is_line_hidden(d, line)
in
  if ieq(hid, 1) then 0
  else let
    val st = doc_line_start(d, line)
    val en = if ilt(iadd(line, 1), doc_nlines(d)) then doc_line_start(d, iadd(line, 1)) else doc_text_len(d)
    val rows = line_source_rows(d, line, wc)
    val () = cur := advance_node_cursor(d, nn, cur, st)
    val prev_line = (if doc_line_is_preview(d, is_read, line) then 1 else 0) : int
    val vanishes = ieq(prev_line, 1) andalso line_hidden_flag(d, nn, cur, en)
    val @(extra, hpad) = line_scan_extras(d, nn, cur, st, en, lh, prev_line)
    val hk = if ieq(prev_line, 1) then doc_line_heading_kind(d, line) else KNone
    val @(snum, sden) = doc_heading_scale_of(hk)
  in
    if vanishes then 0
    else if ieq(prev_line, 1) andalso igt(extra, 0) then
      iadd(extra, hpad)
    else if ieq(prev_line, 1) andalso igt(snum, sden) then let
      val scaled_lh = imax(lh, idiv(imul(lh, snum), sden))
      val pads = iadd(doc_heading_top_pad_of(hk), doc_heading_bottom_pad_of(hk))
    in
      iadd(imul(rows, scaled_lh), pads)
    end else
      iadd(iadd(imul(rows, lh), extra), hpad)
  end
end

(* left = nlines - line lines remain; each step lays out one. *)
fun assign_lines_left{n,t:nat} {k:nat} .<k>. (
  left: int(k), d: !DocOf(n, t), lh: int, line: int, y: int, is_read: int, wc: int, cur: &int >> _
): int =
  if left = 0 then y
  else let
    val step = line_calc_step(d, line, doc_node_count(d), lh, is_read, wc, cur)
    val () = doc_layout_store_line(d, line, y, step)
  in
    assign_lines_left(left - 1, d, lh, iadd(line, 1), iadd(y, step), is_read, wc, cur)
  end

fun assign_lines_from{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lh: int, line: int, y: int, is_read: int, wc: int, cur: &int >> _): int =
  assign_lines_left(airlock_nat(imax(0, isub(doc_nlines(d), line))), d, lh, line, y, is_read, wc, cur)

fun assign_lines{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lh: int, line: int, y: int): int = let
  var cur: int = 0
in
  assign_lines_from(d, lh, line, y, 0, 80, cur)
end

fun stamp_height{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t),i: int(i),k: NodeKind): void =
  if not(doc_visual_active(d)) orelse is_inline(k) orelse is_kind(k,KImage) orelse is_kind(k,KEmbed)
    orelse is_kind(k,KMathb) then ()
  else let
    val first=doc_line_of(d,doc_node_start_at(d,i))
    val finish=doc_line_of(d,imax(doc_node_start_at(d,i),isub(doc_node_end_at(d,i),1)))
    val height=isub(iadd(doc_line_y(d,finish),doc_line_step(d,finish)),doc_line_y(d,first))
  in doc_layout_store_node_height(d,i,imax(0,height)) end

fun stamp_y{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t),lh: int,is_read: int,wc: int,i: int(i)): int = let
  val line=doc_line_of(d,doc_node_start_at(d,i)) val ly=doc_line_y(d,line) val k=doc_node_kind_at(d,i)
  val prev=doc_line_is_preview(d,is_read,line)
in if (is_kind(k,KImage) orelse is_kind(k,KEmbed)) andalso not(prev) then
  iadd(ly,imul(line_source_rows(d,line,wc),lh)) else ly end

(* Each step stamps one of the n nodes. *)
fun stamp_nodes{n,t:nat}{i:nat | i <= n} .<n-i>. (
  d: !DocOf(n, t), n: int(n), lh: int, is_read: int, wc: int, i: int(i)
): void =
  if i >= n then ()
  else let
    val k = doc_node_kind_at(d, i)
    val y=stamp_y(d,lh,is_read,wc,i)
    val () = doc_layout_store_node_y(d, i, y)
    val () = stamp_height(d,i,k)
  in
    stamp_nodes(d, n, lh, is_read, wc, i + 1)
  end

(* left = nlines - i lines remain; each step fills one. *)
fun plain_line_step{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, lh: int, wc: int): int = imul(line_source_rows(d,i,wc),lh)

fun fill_liney_left{nD1,tD1:nat} {k:nat} .<k>. (
  left: int(k), d: !DocOf(nD1, tD1), i: int, lh: int, y: int, wc: int
): int =
  if left = 0 then y
  else let
    val step = plain_line_step(d, i, lh, wc)
    val () = doc_layout_store_line(d, i, y, step)
  in
    fill_liney_left(left - 1, d, iadd(i, 1), lh, iadd(y, step), wc)
  end

fun fill_plain_lines{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lh: int, nlines: int, wc: int): int =
  fill_liney_left(airlock_nat(imax(0, nlines)), d, 0, lh, 0, wc)

fun doc_layout_calc{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lh: int, n: int, is_read: int, colw: int): int = let
  val wc = doc_wrap_cols(colw)
in
  if is_off(doc_is_md(d)) orelse ieq(n, 0) then
    fill_plain_lines(d, lh, doc_nlines(d), wc)
  else let
    val () = doc_layout_ast_prepare(d, lh)
    var cur: int = 0
    val t = assign_lines_from(d, lh, 0, 0, is_read, wc, cur)
    val () = stamp_nodes(d, doc_node_count(d), lh, is_read, wc, 0)
  in
    t
  end
end


(* Incremental relayout after visual rows of lines [first,last] changed with the
   document version unchanged: node visibility and widget heights are as the
   last full layout left them, so only those line steps, the y of every later
   line, and nodes reaching past the first changed line need recomputing. *)
fun restep{nD1,tD1:nat}{n:nat} .<n>. (fuel: int(n),d: !DocOf(nD1, tD1),lh: int,is_read: int,wc: int,line: int,last: int,cur: &int >> _): void =
  if fuel = 0 then () else if igt(line,last) then () else let
    val step=line_calc_step(d,line,doc_node_count(d),lh,is_read,wc,cur)
    val ()=doc_layout_store_line(d,line,doc_line_y(d,line),step)
  in restep(fuel-1,d,lh,is_read,wc,iadd(line,1),last,cur) end
fun reflow{nD1,tD1:nat}{n:nat} .<n>. (fuel: int(n),d: !DocOf(nD1, tD1),line: int,y: int): int =
  if ige(line,doc_nlines(d)) then y else if fuel = 0 then y else let
    val step=doc_line_step(d,line)
    val ()=doc_layout_store_line(d,line,y,step)
  in reflow(fuel-1,d,iadd(line,1),iadd(y,step)) end
fun restamp{n,t:nat}{i:nat | i <= n} .<n-i>. (d: !DocOf(n, t),n: int(n),lh: int,is_read: int,wc: int,i: int(i),from: int): void =
  if i >= n then () else let
    val ()=if igt(doc_node_end_at(d,i),from) then let
        val ()=doc_layout_store_node_y(d,i,stamp_y(d,lh,is_read,wc,i))
      in stamp_height(d,i,doc_node_kind_at(d,i)) end else ()
  in restamp(d,n,lh,is_read,wc,i+1,from) end
fun doc_layout_update{nD1,tD1:nat}(d: !DocOf(nD1, tD1),lh: int,is_read: int,colw: int,first: int,last: int): int = let
  val wc=doc_wrap_cols(colw)
  val nlines=doc_nlines(d)
  val a=imax(0,first) val b=imin(isub(nlines,1),last)
  var cur: int=0
  val ()=restep(airlock_nat(iadd(imax(0,isub(b,a)),1)),d,lh,is_read,wc,a,b,cur)
  val start_y=if igt(a,0) then iadd(doc_line_y(d,isub(a,1)),doc_line_step(d,isub(a,1))) else 0
  val height=reflow(airlock_nat(iadd(imax(0,isub(nlines,a)),1)),d,a,start_y)
  val ()=restamp(d,doc_node_count(d),lh,is_read,wc,0,doc_line_start(d,a))
in height end

implement doc_get_wrap(d) = let
  val wrap = doc_layout_cached_wrap(d)
in
  if igt(wrap, 0) then wrap else 80
end

implement doc_wrap_cols(colw) = let
  val width = isub(colw, 16)
in
  imin(120, imax(25, idiv(width, 9)))
end

implement doc_layout_mode(d, line_height, is_read, colw) = let
  val t0 = performance_now_ns()
  val lh = if ilt(line_height, 8) then 8 else line_height
  val version = doc_layout_version(d)
  val wrap = doc_wrap_cols(colw)
  val key = iadd(lh, imul(wrap, 1000))
  val result =
    if doc_layout_cache_match(d, version, key, is_read) then let
      val @(first, last) = doc_layout_dirty_rows(d)
    in
      if ilt(first, 0) orelse is_off(doc_is_md(d)) orelse ieq(doc_nnodes(d), 0) then doc_layout_cache_height(d)
      else let
        val () = performance_note(PERF_LAYOUT_UPDATES, 1)
        val height = doc_layout_update(d, lh, is_read, colw, first, last)
        val () = doc_visual_index(d)
        val () = doc_layout_cache_store(d, version, key, height, is_read, wrap)
      in
        height
      end
    end else let
      val () = performance_note(PERF_LAYOUT_BUILDS, 1)
      val height = doc_layout_calc(d, lh, doc_nnodes(d), is_read, colw)
      val () = doc_visual_index(d)
      val () = doc_layout_cache_store(d, version, key, height, is_read, wrap)
    in
      height
    end
  val () = performance_phase_end(PERF_PHASE_DOC_LAYOUT, t0)
in
  result
end

implement doc_layout(d, line_height) =
  doc_layout_mode(d, line_height, 0, 800)
