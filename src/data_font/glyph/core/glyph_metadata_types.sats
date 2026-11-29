staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"

typedef GlyphProperty = @{
    kind = GdefGlyphKind,
    attachment = int
}

typedef GlyphPropertyView = @{
    found = bool,
    property = GlyphProperty
}

datatype GlyphClassSource =
      GlyphClassesGdef
    | GlyphClassesUnicode

typedef GlyphMetadataInfo = @{
    font = int,
    glyphs = int,
    classes = bool,
    attachments = bool,
    source = GlyphClassSource
}

datavtype GlyphPropertyRows(int,int) =
    {n:nat}{i:nat | i <= n}{l:addr} GlyphPropertyRows(n, i) of (
        arrayptr(GlyphProperty, l, n),
        int(n),
        int(i)
    )

(* The metadata of the font whose GDEF was bound to the first m bytes of its image (the mark sets carry
   that length): a query of it over an image of at least m bytes reads with no run-time bind. *)
datavtype GlyphMetadataOf(int) =
    {m:nat}{n:nat} GlyphMetadata(m) of (
        GlyphMetadataInfo,
        GlyphPropertyRows(n, n),
        GdefMarkSetsOf(m)
    )

(* The holder that does not carry the image length in its type (a cache slot, a parse result): its
   metadata is opened by a pattern where it is read, the length compared once per stage. *)
datavtype GlyphMetadata =
    {m:nat} GlyphMetadataBox of GlyphMetadataOf(m)

datavtype GlyphMetadataRead =
      GlyphMetadataAccepted of GlyphMetadata
    | GlyphMetadataRejected of OtError
