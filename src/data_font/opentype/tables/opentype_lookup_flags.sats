staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"

(* A flag word of a caller that holds no bound: tested as a uint16 (a value outside is OtFormat). *)
fun ot_lookup_flags_of{c:int}(code: int(c)):<> OtFlagsRead
(* The same for a word read as a uint16 (the face for typed callers): no range test. *)
fun ot_lookup_flags_at{c:nat | c <= 65535}(code: int(c)):<> OtFlagsRead
(* Context matchers accept an already eligible current glyph and use this
   filter for neighbours. Outer lookup traversal must ALSO filter the current
   glyph before testing coverage. RTL does not determine text direction. *)
fun ot_lookup_skips_context(
    flags: OtLookupFlags,
    kind: GdefGlyphKind,
    attachment: natLte(65535),
    member: bool
):<1> bool
