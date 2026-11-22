#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_resolution.sats"
staload "data_text/bidi/bidi_document.sats"
staload "data_text/bidi/bidi_predicates.sats"
(* Paragraph at i < c ends strictly after i: c - i shrinks per scalar. *)
fun paragraph_end {c,i:nat | i < c} .<c-i>. (
  c: int(c), map: !PropertyMap(2), text: !ScalarText, i: int(i)): [j:int | i < j; j <= c] int(j) = let
  val cp = scalar_value(text,i)
  val kind = bidi_class_of(property_value(map,cp))
  val following = i + 1
in if bidi_is_paragraph_separator(kind) then
    (if following < c then (if ieq(cp,13) andalso ieq(scalar_value(text,following),10) then following + 1 else following)
      else following)
  else if following < c then paragraph_end(c,map,text,following) else following end

fun store_paragraph {w,d:nat}{n:nat} .<n>. (
  n: int(n), document: !BidiDocumentOf(d), work: !BidiWorkOf(w), i: int, finish: int, base: int
): void = if n = 0 then () else let
  val () = bidi_document_store(document,bidi_source_index(work,i),bidi_level(work,i),base,finish)
in store_paragraph(n-1,document,work,iadd(i,1),finish,base) end

fun build_paragraph {d:nat}{c,i:nat | i < c} (
  document: !BidiDocumentOf(d), map: !PropertyMap(2), text: !ScalarText,
  brackets: !BidiBrackets, direction: ParagraphDirection, c: int(c), start: int(i)
): [j:int | i < j; j <= c] int(j) = let
  val finish = paragraph_end(c,map,text,start)
  val work = bidi_make_range(map,text,start,finish)
  val base = bidi_resolve(work,text,brackets,direction)
  val () = store_paragraph(airlock_nat(bidi_count(work)),document,work,0,finish,base)
  val () = bidi_dispose(work)
in finish end

fun build_all {d:nat}{c,i:nat | i <= c} .<c-i>. (
  document: !BidiDocumentOf(d), map: !PropertyMap(2), text: !ScalarText,
  brackets: !BidiBrackets, direction: ParagraphDirection, c: int(c), start: int(i)
): void = if start >= c then () else let
    val finish = build_paragraph(document,map,text,brackets,direction,c,start)
  in build_all(document,map,text,brackets,direction,c,finish) end

implement bidi_document_make(map,text,brackets,direction) = let
  val n = airlock_nat(scalar_count(text))
  val document = bidi_document_blank(n)
  val () = build_all(document,map,text,brackets,direction,n,0)
in document end
