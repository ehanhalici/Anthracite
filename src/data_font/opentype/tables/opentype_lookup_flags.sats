staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"

(* A flag word of a caller that holds no bound: lifted at the entry, then tested as a uint16. *)
fun ot_lookup_flags_of(code: int):<> OtFlagsRead
(* The same for a word read as a uint16 (the face for typed callers): no range test. *)
fun ot_lookup_flags_at{c:nat | c <= 65535}(code: int(c)):<> OtFlagsRead
(* Context matchers accept an already eligible current glyph and use this
   filter for neighbours. Outer lookup traversal must ALSO filter the current
   glyph before testing coverage. RTL does not determine text direction. *)
fun ot_lookup_skips_context(
    flags: OtLookupFlags,
    kind: GdefGlyphKind,
    attachment: int,
    member: bool
):<1> bool
