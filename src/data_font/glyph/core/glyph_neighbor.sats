staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_neighbor_types.sats"

(* Logical-order neighbour, not visual/RTL motion. The current node is already
   selected by the outer lookup; only subsequent context nodes are filtered.
   Default-ignorable/ZWJ script policies and input feature masks are separate.
   Metadata and bytes must refer to the same immutable parent font. *)
fun glyph_neighbor{nb:nat}{phase:int}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    metadata: !GlyphMetadataOf(gm),
    run: !GlyphRun(phase),
    flags: OtLookupFlags,
    set: natLte(65535),
    node: GlyphLinkId,
    travel: GlyphTravel
):<1> GlyphNeighbor
