#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"
fun parsed{nb:nat}(b: !BufN(nb),s: OtSpan,glyphs: int): OtReverseSlotRead = case+ gsub_reverse_parse_in(b,s,glyphs) of
  | ~ReverseRejected(e) => ReverseSlotRejected(e) | ~ReverseAccepted(t) => ReverseSlotAccepted(ReverseSlot(t))
fun direct{nb:nat}(b: !BufN(nb),s: OtSpan,glyphs: int,a: OtLookupKind(1)): OtReverseSlotRead = case+ a of
  | SubReverse() => parsed(b,s,glyphs) | SubSingle() => ReverseSlotRejected(ot_error(OtUnsupported(),s))
  | SubMultiple() => ReverseSlotRejected(ot_error(OtUnsupported(),s))
  | SubAlternate() => ReverseSlotRejected(ot_error(OtUnsupported(),s))
  | SubLigature() => ReverseSlotRejected(ot_error(OtUnsupported(),s))
  | SubContext() => ReverseSlotRejected(ot_error(OtUnsupported(),s))
  | SubChained() => ReverseSlotRejected(ot_error(OtUnsupported(),s))
  | SubExtension() => ReverseSlotRejected(ot_error(OtUnsupported(),s))
fun resolved{nb:nat}(b: !BufN(nb),s: OtSpan,glyphs: int,a: OtLookupKind(1)): OtReverseSlotRead = case+ a of
  | SubExtension() => (case+ ot_extension_parse_in(b,s,OtSubstitution()) of | ~ExtensionRejected(e) => ReverseSlotRejected(e)
    | ~ExtensionAccepted(t) => direct(b,t.span,glyphs,t.action))
  | SubReverse() => direct(b,s,glyphs,a) | SubSingle() => direct(b,s,glyphs,a) | SubMultiple() => direct(b,s,glyphs,a)
  | SubAlternate() => direct(b,s,glyphs,a) | SubLigature() => direct(b,s,glyphs,a)
  | SubContext() => direct(b,s,glyphs,a) | SubChained() => direct(b,s,glyphs,a)
implement ot_reverse_slot_parse_in(b,h,glyphs,index) = let
  val child=ot_lookup_subtable_child_in(b,h.span,ot_lookup_header_floor(h),index)
in case+ child.kind of | ChildPresent() => resolved(b,child.span,glyphs,h.action)
  | ChildMissing() => ReverseSlotRejected(ot_error(OtBounds(),h.span))
  | ChildInvalid() => ReverseSlotRejected(ot_error(OtBounds(),h.span)) end
implement ot_reverse_slot_parse(b,h,glyphs,index) = let
  val () = buf_index_borrow(b)
  val r = ot_reverse_slot_parse_in(b,h,glyphs,index)
  val () = buf_unindex_borrow(b)
in r end
