#include "data_font/opentype/position_lookup/ot_position_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn resolved{nb:nat}(b: !BufN(nb), s: OtSpan, a: OtLookupKind(2)):<1> OtExtensionRead(2) =
    case+ a of
    | PosExtension() => ot_extension_parse(b, s, OtPositioning())
    | PosSingle() => ExtensionAccepted(@{span = s, action = a})
    | PosPair() => ExtensionAccepted(@{span = s, action = a})
    | PosCursive() => ExtensionAccepted(@{span = s, action = a})
    | PosMarkBase() => ExtensionAccepted(@{span = s, action = a})
    | PosMarkLigature() => ExtensionAccepted(@{span = s, action = a})
    | PosMarkMark() => ExtensionAccepted(@{span = s, action = a})
    | PosContext() => ExtensionAccepted(@{span = s, action = a})
    | PosChained() => ExtensionAccepted(@{span = s, action = a})

implement ot_position_graph_child(b, h, index) = let
    val child = ot_lookup_subtable_child_in(b, h.span, ot_lookup_header_floor(h), index)
in
    case+ child.kind of
    | ChildMissing() => ExtensionRejected(ot_error(OtBounds(), h.span))
    | ChildInvalid() => ExtensionRejected(ot_error(OtBounds(), h.span))
    | ChildPresent() => resolved(b, child.span, h.action)
end
