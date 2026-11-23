#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast_dump.sats"

implement kind_name(k) = case+ k of
  | KNone() => "None"
  | KPara() => "Para"
  | KH1() => "H1" | KH2() => "H2" | KH3() => "H3" | KH4() => "H4" | KH5() => "H5" | KH6() => "H6"
  | KUl() => "Ul" | KOl() => "Ol" | KLi() => "Li"
  | KQuote() => "Quote" | KCode() => "Code" | KHr() => "Hr" | KTable() => "Table"
  | KText() => "Text" | KWiki() => "Wiki" | KEmbed() => "Embed" | KTag() => "Tag" | KTask() => "Task"
  | KFn() => "Fn" | KFndef() => "Fndef" | KHigh() => "High" | KMath() => "Math" | KMathb() => "Mathb" | KFm() => "Fm"
  | KImage() => "Image" | KTd() => "Td" | KBold() => "Bold" | KItalic() => "Italic" | KStrike() => "Strike" | KLink() => "Link"
  | KMark() => "Mark" | KRaw() => "Raw" | KInfo() => "Info" | KEscape() => "Escape" | KCodeSpan() => "CodeSpan" | KUrl() => "Url"
  | KHtmlBlock() => "HtmlBlock" | KHtmlInline() => "HtmlInline" | KBreak() => "Break" | KComment() => "Comment" | KBlockId() => "BlockId"
  | KCallout() => "Callout" | KCalloutHead() => "CalloutHead" | KTableRow() => "Row" | KTableCell() => "Cell" | KTableDelim() => "Delim"
  | KLinkDest() => "LinkDest" | KLinkTitle() => "LinkTitle" | KWikiTarget() => "WikiTarget" | KWikiHeading() => "WikiHeading"
  | KWikiBlock() => "WikiBlock" | KWikiAlias() => "WikiAlias" | KFnInline() => "FnInline" | KMathBlock() => "MathBlock"
  | KDirective() => "Directive"

implement kind_is_leaf(k) = case+ k of
  | KText() => true | KMark() => true | KRaw() => true | KInfo() => true
  | KEscape() => true | KTag() => true | KTask() => true | KFn() => true
  | KUrl() => true | KHtmlInline() => true | KBreak() => true | KBlockId() => true
  | KTableDelim() => true | KLinkDest() => true | KLinkTitle() => true
  | KWikiTarget() => true | KWikiHeading() => true | KWikiBlock() => true | KWikiAlias() => true
  | KHr() => true | KHtmlBlock() => true | KDirective() => true | KNone() => true
  | KTd() => true
  | KPara() => false | KH1() => false | KH2() => false | KH3() => false
  | KH4() => false | KH5() => false | KH6() => false | KUl() => false
  | KOl() => false | KLi() => false | KQuote() => false | KCode() => false
  | KTable() => false | KWiki() => false | KEmbed() => false | KFndef() => false
  | KHigh() => false | KMath() => false | KMathb() => false | KFm() => false
  | KImage() => false | KBold() => false | KItalic() => false | KStrike() => false
  | KLink() => false | KCodeSpan() => false | KComment() => false | KCallout() => false
  | KCalloutHead() => false | KTableRow() => false | KTableCell() => false | KFnInline() => false
  | KMathBlock() => false

implement kind_is_container(k) = not(kind_is_leaf(k))

implement kind_is_block(k) = case+ k of
  | KPara() => true | KH1() => true | KH2() => true | KH3() => true
  | KH4() => true | KH5() => true | KH6() => true | KUl() => true
  | KOl() => true | KLi() => true | KQuote() => true | KCode() => true
  | KHr() => true | KTable() => true | KFndef() => true | KFm() => true
  | KHtmlBlock() => true | KCallout() => true | KCalloutHead() => true
  | KTableRow() => true | KTableCell() => true | KTableDelim() => true
  | KMathBlock() => true | KDirective() => true
  | KNone() => false | KText() => false | KWiki() => false | KEmbed() => false
  | KTag() => false | KTask() => false | KFn() => false | KHigh() => false
  | KMath() => false | KMathb() => false | KImage() => false | KTd() => false
  | KBold() => false | KItalic() => false | KStrike() => false | KLink() => false
  | KMark() => false | KRaw() => false | KInfo() => false | KEscape() => false
  | KCodeSpan() => false | KUrl() => false | KHtmlInline() => false | KBreak() => false
  | KComment() => false | KBlockId() => false | KLinkDest() => false | KLinkTitle() => false
  | KWikiTarget() => false | KWikiHeading() => false | KWikiBlock() => false | KWikiAlias() => false
  | KFnInline() => false

fun dump_char(dst: &Buf >> _, c: int): void = buf_push(dst, c)

fun dump_str_m {rem:nat} .<rem>. (
  dst: &Buf >> _, s: string, rem: int(rem), i: int
): void =
  if rem > 0 then let
    val () = dump_char(dst, c_str_byte(s, i))
  in
    dump_str_m(dst, s, rem - 1, iadd(i, 1))
  end else ()

fun dump_str(dst: &Buf >> _, s: string): void = let
  val n = c_strlen(s)
in
  dump_str_m(dst, s, airlock_nat(n), 0)
end

(* Largest power of ten whose leading digit of v is nonzero (k bounds the steps). *)
fun dump_place{k:nat} .<k>. (k: int(k), v: int, place: int): int =
  if k = 0 then place else if ige(idiv(v, place), 10) then dump_place(k - 1, v, imul(place, 10)) else place
fun dump_places{k:nat} .<k>. (k: int(k), dst: &Buf >> _, v: int, place: int): void =
  if k = 0 then () else if ile(place, 0) then ()
  else let val () = dump_char(dst, iadd(48, imod(idiv(v, place), 10))) in dump_places(k - 1, dst, v, idiv(place, 10)) end
(* Most significant digit first; nothing for 0. *)
fun dump_digits {v:nat} (dst: &Buf >> _, v: int(v)): void =
  if v > 0 then dump_places(11, dst, v, dump_place(10, v, 1)) else ()

fun dump_int(dst: &Buf >> _, v: int): void =
  if v < 0 then let
    val () = dump_char(dst, 126) (* ~ *)
    val pv = ~v
    val () = if pv = 0 then dump_char(dst, 48) else dump_digits(dst, airlock_nat(pv))
  in
  end else if v = 0 then dump_char(dst, 48)
  else dump_digits(dst, airlock_nat(v))

fun node_valid{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): bool = i >= 0 andalso i < doc_nnodes(d)
fun dump_label{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, dst: &Buf >> _): void = let
  val () = dump_str(dst, kind_name(doc_node_kind(d, i)))
  val () = dump_char(dst, 91)
  val () = dump_int(dst, doc_node_start(d, i))
  val () = dump_char(dst, 44)
  val () = dump_int(dst, doc_node_end(d, i))
in dump_char(dst, 93) end

(* Pre-order over the subtree of root without a stack, through the parent links:
   going down to a first child writes "(", across to a sibling " ", back up ")".
   descend: i is still to be written; otherwise its subtree is done.
   left bounds the steps still allowed: a pre-order walk of a tree of n nodes
   takes at most two steps per node (down to it, back up from it), so
   2n + 2 steps cover every subtree of the document. *)
fun dump_tree_left{nD1,tD1:nat} {k:nat} .<k>. (
  left: int(k), d: !DocOf(nD1, tD1), root: int, i: int, descend: bool, dst: &Buf >> _
): void =
  if left = 0 then ()
  else if descend then let
      val () = dump_label(d, i, dst)
      val fc = doc_node_first_child(d, i)
    in
      if node_valid(d, fc) then let val () = dump_char(dst, 40) in dump_tree_left(left - 1, d, root, fc, true, dst) end
      else dump_tree_left(left - 1, d, root, i, false, dst)
    end
  else if ieq(i, root) then ()
  else let val s = doc_node_next_sib(d, i) in
    if node_valid(d, s) then let val () = dump_char(dst, 32) in dump_tree_left(left - 1, d, root, s, true, dst) end
    else let val p = doc_node_parent(d, i) val () = dump_char(dst, 41) in
      if node_valid(d, p) then dump_tree_left(left - 1, d, root, p, false, dst) else () end
  end

fun dump_node{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, n: int, dst: &Buf >> _): void =
  dump_tree_left(airlock_nat(iadd(imul(2, imax(0, n)), 2)), d, i, i, true, dst)

(* left = n - i nodes remain; each step visits one. *)
fun dump_roots_left{nD1,tD1:nat} {k:nat} .<k>. (
  left: int(k), d: !DocOf(nD1, tD1), i: int, n: int, dst: &Buf >> _, is_first: bool
): void =
  if left = 0 then ()
  else if doc_node_parent(d, i) < 0 then let
    val () = if not(is_first) then dump_char(dst, 32) else ()
    val () = dump_node(d, i, n, dst)
  in
    dump_roots_left(left - 1, d, iadd(i, 1), n, dst, false)
  end else dump_roots_left(left - 1, d, iadd(i, 1), n, dst, is_first)

implement ast_dump(d, dst) = let
  val n = doc_nnodes(d)
in
  if n > 0 then dump_roots_left(airlock_nat(n), d, 0, n, dst, true)
  else ()
end
