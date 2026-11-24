#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
fun resolved{nb:nat}(b: !BufN(nb),s: OtSpan,a: OtLookupKind(1)): OtExtensionRead(1) = case+ a of
  | SubExtension() => ot_extension_parse_in(b,s,OtSubstitution())
  | SubSingle() => ExtensionAccepted(@{span=s,action=a}) | SubMultiple() => ExtensionAccepted(@{span=s,action=a})
  | SubAlternate() => ExtensionAccepted(@{span=s,action=a}) | SubLigature() => ExtensionAccepted(@{span=s,action=a})
  | SubContext() => ExtensionAccepted(@{span=s,action=a}) | SubChained() => ExtensionAccepted(@{span=s,action=a})
  | SubReverse() => ExtensionAccepted(@{span=s,action=a})
implement ot_substitution_graph_child_in(b,h,index) = let
  val child=ot_lookup_subtable_child_in(b,h.span,ot_lookup_header_floor(h),index)
in case+ child.kind of | ChildMissing() => ExtensionRejected(ot_error(OtBounds(),h.span))
  | ChildInvalid() => ExtensionRejected(ot_error(OtBounds(),h.span))
  | ChildPresent() => resolved(b,child.span,h.action) end
implement ot_substitution_graph_child(b,h,index) = let
  val () = buf_index_borrow(b)
  val r = ot_substitution_graph_child_in(b,h,index)
  val () = buf_unindex_borrow(b)
in r end
