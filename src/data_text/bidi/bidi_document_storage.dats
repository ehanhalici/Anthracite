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
#include "data_text/unicode/buf_view.hats"

implement bidi_document_count(document) = let val+ BidiDocument(levels,bases,ends,n) = document in n end
implement bidi_document_level(document,i) = case+ document of
  | @BidiDocument(levels,bases,ends,n) => let
      val k = field_get(levels,i) prval () = fold@(document) in k end
implement bidi_document_base(document,i) = case+ document of
  | @BidiDocument(levels,bases,ends,n) => let
      val k = field_get(bases,i) prval () = fold@(document) in k end
implement bidi_document_paragraph_end(document,i) = case+ document of
  | @BidiDocument(levels,bases,ends,n) => let
      val k = field_get32(ends,i) prval () = fold@(document) in k end
implement bidi_document_dispose(document) = let
  val+ ~BidiDocument(levels,bases,ends,n) = document
  val () = buf_free(levels)
  val () = buf_free(bases)
in buf_free(ends) end
