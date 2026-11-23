#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef VISUAL_PROJECTION_MAKE_BUFFER_INITIAL_BYTES = 256

staload "airlock.sats"
staload "mem.sats"
staload "flag.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/visual/visual_layout.sats"
(* mask[i, i + left) = v; the entry proves i + left <= capacity (bufn_reserve
   states it as a static index, a no-op while the mask covers the document). *)
fun span_fill{c,n,i:nat | i + n <= c} .<n>. (left: int(n),mask: !BufN(c),i: int(i),v: int): void =
  if left = 0 then () else let val ()=bufn_set(mask,i,v) in span_fill(left-1,mask,i+1,v) end
fun span_fill_in{c:nat}(mask: &BufN(c) >> BufN(c2),lo: int,hi: int,v: int): #[c2:nat] void = let
  val a=airlock_nat(lo) val b=airlock_nat(hi)
  val ()=bufn_reserve(mask,b)
in if a > b then () else span_fill(b - a,mask,a,v) end
fun mask_fill(mask: &Buf >> _,lo: int,hi: int,v: int): void = let
  val ()=buf_index_var(mask)
  val ()=span_fill_in(mask,lo,hi,v)
in buf_unindex_var(mask) end
(* The node under a parent link read from node i: None when there is no parent
   (~1) or the link leaves the table. *)
fun parent_of{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): Option_vt(NodeIx(n)) =
  node_ix(doc_node_count(d), doc_node_parent_at(d, i))

(* The list marker of an item: KMark directly under KLi. *)
fun list_mark_item{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): Option_vt(NodeIx(n)) =
  if is_kind(doc_node_kind_at(d, i), KMark) then (
    case+ parent_of(d, i) of
    | ~None_vt() => None_vt()
    | ~Some_vt(p) => if is_kind(doc_node_kind_at(d, p), KLi) then Some_vt(p) else None_vt()
  ) else None_vt()
fun in_ordered_list{n,t:nat}{li:nat | li < n}(d: !DocOf(n, t), li: int(li)): bool =
  case+ parent_of(d, li) of
  | ~None_vt() => false
  | ~Some_vt(list) => is_kind(doc_node_kind_at(d, list), KOl)

(* "- " of a bullet item without a task box: read mode draws it as "• ". *)
fun is_bullet_mark{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): bool =
  case+ list_mark_item(d, i) of
  | ~None_vt() => false
  | ~Some_vt(li) => not(in_ordered_list(d, li)) andalso ilt(doc_find_child(d, li, KTask), 0)
(* "12. " of an ordered item: read mode keeps the number as written. *)
fun is_ordered_mark{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): bool =
  case+ list_mark_item(d, i) of
  | ~None_vt() => false
  | ~Some_vt(li) => in_ordered_list(d, li)

fun is_table_pipe_mark{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): bool = let
  val k = doc_node_kind_at(d, i)
  val p_k = (case+ parent_of(d, i) of
    | ~None_vt() => KNone
    | ~Some_vt(p) => doc_node_kind_at(d, p)) : NodeKind
in
  is_kind(k, KMark) andalso is_kind(p_k, KTableRow)
end

fun hidden_markup{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): bool = let
  val k = doc_node_kind_at(d, i)
  val p_k = (case+ parent_of(d, i) of
    | ~None_vt() => KNone
    | ~Some_vt(p) => doc_node_kind_at(d, p)) : NodeKind
  val h_mark = is_kind(k, KMark) andalso not(is_bullet_mark(d, i)) andalso not(is_ordered_mark(d, i)) andalso not(is_table_pipe_mark(d, i))
in
  h_mark orelse is_kind(k, KLinkDest) orelse is_kind(k, KLinkTitle)
  orelse is_kind(k, KTableDelim) orelse is_kind(p_k, KMathb)
  orelse ine(anth_iand(doc_node_flags_at(d, i), FL_READ_HIDDEN), 0)
end

fun apply_callout_prefix_mask{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), mask: &Buf >> _, i: int(i), st: int): void =
  case+ parent_of(d, i) of
  | ~None_vt() => ()
  | ~Some_vt(p) =>
      if is_kind(doc_node_kind_at(d, p), KCallout) andalso ige(st, 0) then let
        val ls = doc_line_start(d, doc_line_of(d, st))
      in
        if ige(ls, 0) andalso igt(st, ls) then mask_fill(mask, ls, st, 0) else ()
      end else ()

(* Digits inside sub / sup text (and a footnote marker) are drawn as the subscript /
   superscript digit glyphs: mask 3 = superscript, 4 = subscript. *)
fun mask_fill_script{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), mask: &Buf >> _, i: int(i), st: int, en: int): void = let
  val sty = ast_style(d, i)
in
  if ine(anth_iand(sty, STYLE_SUP), 0) then mask_fill(mask, st, en, 3)
  else if ine(anth_iand(sty, STYLE_SUB), 0) then mask_fill(mask, st, en, 4)
  else ()
end

fun apply_preview_node_mask{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), mask: &Buf >> _, i: int(i), st: int, en: int): void = let
  val k = doc_node_kind_at(d, i)
  val () = apply_callout_prefix_mask(d, mask, i, st)
in
  if hidden_markup(d, i) andalso ige(st, 0) andalso ilt(st, en) then
    mask_fill(mask, st, en, 0)
  else if is_bullet_mark(d, i) andalso ige(st, 0) andalso ilt(st, en) then
    mask_fill(mask, st, iadd(st, 1), 2)
  else if is_kind(k, KEscape) andalso ige(st, 0) andalso ilt(st, en) then
    mask_fill(mask, st, iadd(st, 1), 0)
  else if (is_kind(k, KText) orelse is_kind(k, KRaw)) andalso ige(st, 0) andalso ilt(st, en) then
    mask_fill_script(d, mask, i, st, en)
  else if is_kind(k, KQuote) andalso ige(st, 0) then let
    val cs = doc_node_cstart_at(d, i)
  in
    if igt(cs, st) then mask_fill(mask, st, cs, 0) else ()
  end else ()
end

fun apply_node_mask{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), key: VisualKey, mask: &Buf >> _, i: int(i)): void = let
  val st = doc_node_start_at(d, i)
  val en = doc_node_end_at(d, i)
  val line = doc_line_of(d, st)
  val l_hid = doc_is_line_hidden(d, line)
  val is_raw = ige(line, key.rawStart) andalso ile(line, key.rawFinish)
in
  if ieq(l_hid, 1) orelse is_on(doc_node_hidden_at(d, i)) then
    (if ige(st, 0) andalso ilt(st, en) then mask_fill(mask, st, en, 0) else ())
  else if not(is_raw) then
    apply_preview_node_mask(d, mask, i, st, en)
  else ()
end

fun nodes{n,t:nat}{i:nat | i <= n} .<n-i>. (d: !DocOf(n, t), n: int(n), key: VisualKey, mask: &Buf >> _, i: int(i)): void =
  if i >= n then () else let
    val () = apply_node_mask(d, key, mask, i)
  in
    nodes(d, n, key, mask, i + 1)
  end

(* U+2022 as UTF-8 at text[a, a + 3). *)
fun emit_bullet{c,a:nat | a + 3 <= c}(text: !BufN(c), at: int(a)): int(a + 3) = let
  val () = bufn_set(text, at, 226)
  val () = bufn_set(text, at + 1, 128)
  val () = bufn_set(text, at + 2, 162)
in
  at + 3
end

(* A digit as its superscript (sub false) or subscript glyph at text[a, a + 3); any
   other byte is copied. The result is the end of what was written. *)
fun emit_script{c,a:nat | a + 3 <= c}(text: !BufN(c), at: int(a), b: int, sub: bool): [r:nat | a < r; r <= a + 3] int(r) =
  if b >= 48 andalso b <= 57 then (
    if sub then let
      val () = bufn_set(text, at, 226)
      val () = bufn_set(text, at + 1, 130)
      val () = bufn_set(text, at + 2, 128 + (b - 48))
    in at + 3 end
    else if b >= 52 orelse b = 48 then let
      val () = bufn_set(text, at, 226)
      val () = bufn_set(text, at + 1, 129)
      val () = bufn_set(text, at + 2, 176 + (b - 48))
    in at + 3 end
    else let
      val () = bufn_set(text, at, 194)
      val () = bufn_set(text, at + 1, (if b = 49 then 185 else if b = 50 then 178 else if b = 51 then 179 else 176))
    in at + 2 end
  ) else let
    val () = bufn_set(text, at, b)
  in at + 1 end

(* Position i of n: mask[i] and map word i are inside by i + left <= n, the
   output offset a <= 3i keeps text[a, a + 3) inside 3n. *)
fun project{nD1,tD1:nat}{cm,ct,cp,k,i,a:nat | i + k <= cm; 3*(i + k) <= ct; 4*(i + k) + 4 <= cp; a <= 3*i; i + k <= tD1} .<k>. (
  left: int(k), d: !DocOf(nD1, tD1), mask: !BufN(cm), text: !BufN(ct), map: !BufN(cp), i: int(i), at: int(a)
): [r:nat | r <= 3*(i + k)] int(r) =
  if left = 0 then let val () = bufn_set32(map, i, at) in at end else let
    val () = bufn_set32(map, i, at)
    val m = bufn_get(mask, i)
  in
    if ieq(m, 2) then project(left - 1, d, mask, text, map, i + 1, emit_bullet(text, at))
    else if ieq(m, 3) orelse ieq(m, 4) then
      project(left - 1, d, mask, text, map, i + 1, emit_script(text, at, doc_byte_at(d, i), ieq(m, 4)))
    else let
      val byte = doc_byte_at(d, i)
    in
      if ine(m, 0) orelse ieq(byte, 10) then let
        val () = bufn_set(text, at, byte)
      in project(left - 1, d, mask, text, map, i + 1, at + 1) end
      else project(left - 1, d, mask, text, map, i + 1, at)
    end
  end

(* Mask, text and map are sized for n bytes where they are made; bufn_reserve
   restates the three capacities as static indices (no-ops then). *)
fun project_run{nD1,tD1:nat}{cm,ct,cp,m:nat | m <= tD1}(d: !DocOf(nD1, tD1), mask: &BufN(cm) >> BufN(cm2), text: &BufN(ct) >> BufN(ct2), map: &BufN(cp) >> BufN(cp2), m: int(m)): #[cm2,ct2,cp2:nat] void = let
  val () = bufn_reserve(mask, m)
  val () = bufn_reserve(text, 3 * m)
  val () = bufn_reserve(map, 4 * m + 4)
  val length = project(m, d, mask, text, map, 0, 0)
  val () = bufn_set_len(text, length)
in () end

(* The n bytes of the text: n past the end of the text is the end of the text. *)
fun project_all{nD1,tD1:nat}{cm,ct,cp:nat}(d: !DocOf(nD1, tD1), mask: &BufN(cm) >> BufN(cm2), text: &BufN(ct) >> BufN(ct2), map: &BufN(cp) >> BufN(cp2), n: int): #[cm2,ct2,cp2:nat] void = let
  val nn = airlock_nat(n)
  val t = doc_text_len(d)
in
  if nn > t then project_run(d, mask, text, map, t)
  else project_run(d, mask, text, map, nn)
end

fun project_buffers{nD1,tD1:nat}(d: !DocOf(nD1, tD1), mask: &Buf >> _, text: &Buf >> _, map: &Buf >> _, n: int): void = let
  val () = buf_index_var(mask)
  val () = buf_index_var(text)
  val () = buf_index_var(map)
  val () = project_all(d, mask, text, map, n)
  val () = buf_unindex_var(map)
  val () = buf_unindex_var(text)
  val () = buf_unindex_var(mask)
in () end

(* A document past this size gets an empty projection: the byte counts below stay inside int. *)
macdef VISUAL_PROJECTION_MAX_BYTES = 268435454
implement visual_projection_make(d, key) =
  let val n = if igt(doc_text_len(d), VISUAL_PROJECTION_MAX_BYTES) then 0 else doc_text_len(d)
    var mask = buf_make(imax(1, n)) val () = buf_zero(mask)
    val () = mask_fill(mask, 0, n, 1)
    val () = nodes(d, doc_node_count(d), key, mask, 0)
    var text = buf_make(imax(1, imul(n, 3))) var map = buf_make(imul(iadd(n, 1), 4))
    val () = project_buffers(d, mask, text, map, n) val () = buf_free(mask)
    (* nlines+1 row offsets, then the pending-line count (visual_rows_pending). *)
    val words=iadd(doc_nlines(d),2)
    var lines=buf_make(imul(words,WORD32_BYTES)) val ()=buf_zero(lines) val ()=buf_extend(lines,airlock_nat(imul(words,WORD32_BYTES)))
  in VisualRows(text,map,lines,buf_make(VISUAL_PROJECTION_MAKE_BUFFER_INITIAL_BYTES),0,key,visual_plans_make(VISUAL_ROW_PLAN_CACHE_ENTRIES,doc_nlines(d))) end
