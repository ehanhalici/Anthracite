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
#include "data_text/unicode/buf_slot.hats"

implement bidi_document_blank{n}(count) = BidiDocument(alloc(count),alloc(count),alloc(4*count),count)

implement bidi_document_count(document) = let val+ BidiDocument(levels,bases,ends,n) = document in n end
implement bidi_document_level(document,i) = let
  val+ BidiDocument(levels,bases,ends,n) = document
  val k = slot_check(i,n)
in if k >= 0 then bufn_get(levels,k) else anth_die_int() end
implement bidi_document_base(document,i) = let
  val+ BidiDocument(levels,bases,ends,n) = document
  val k = slot_check(i,n)
in if k >= 0 then bufn_get(bases,k) else anth_die_int() end
implement bidi_document_paragraph_end(document,i) = let
  val+ BidiDocument(levels,bases,ends,n) = document
  val k = slot_check(i,n)
in if k >= 0 then bufn_get32(ends,k) else anth_die_int() end
implement bidi_document_store(document,i,level,base,finish) = let
  val+ BidiDocument(levels,bases,ends,n) = document
  val k = slot_check(i,n)
in if k >= 0 then let
    val () = bufn_set(levels,k,level)
    val () = bufn_set(bases,k,base)
  in bufn_set32(ends,k,finish) end else anth_die_void() end
implement bidi_document_dispose(document) = let
  val+ ~BidiDocument(levels,bases,ends,n) = document
  val () = bufn_free(levels)
  val () = bufn_free(bases)
in bufn_free(ends) end
