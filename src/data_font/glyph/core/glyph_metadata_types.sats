staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/private/ot_filled_table.sats"
staload "data_font/opentype/definition/gdef_types.sats"

(* The attachment class is a uint16 (gdef_mark_attachment_n). *)
typedef GlyphProperty = [a:nat | a <= 65535] @{
    kind = GdefGlyphKind,
    attachment = int(a)
}

(* A glyph of the font has a property (found); one outside it has none: the unclassified kind and
   attachment class 0, which the index b holds (a missing glyph never carries a class). *)
typedef GlyphPropertyView = [b:bool][a:nat | a <= 65535; b || a == 0] @{
    found = bool(b),
    property = @{kind = GdefGlyphKind, attachment = int(a)}
}

datatype GlyphClassSource =
      GlyphClassesGdef
    | GlyphClassesUnicode

(* The glyph count is the row count n of the property table the info sits beside (0 for the hollow face). *)
typedef GlyphMetadataInfoOf(n:int) = @{
    font = FaceId,
    glyphs = int(n),
    classes = bool,
    attachments = bool,
    source = GlyphClassSource
}

typedef GlyphMetadataInfo = [n:nat | n <= 65535] GlyphMetadataInfoOf(n)

vtypedef GlyphPropertyRows(n:int,i:int) = OtFilledTable(GlyphProperty, n, i)

(* The metadata of the font whose GDEF was bound to the first m bytes of its image (the mark sets carry
   that length): a query of it over an image of at least m bytes reads with no run-time bind. *)
datavtype GlyphMetadataOf(int) =
    {m:nat}{n:nat | n <= 65535} GlyphMetadata(m) of (
        GlyphMetadataInfoOf(n),
        GlyphPropertyRows(n, n),
        GdefMarkSetsOf(m)
    )

(* The holder that does not carry the image length in its type (a cache slot, a parse result): its
   metadata is opened by a pattern where it is read, the length compared once per stage. *)
datavtype GlyphMetadata =
    {m:nat} GlyphMetadataBox of GlyphMetadataOf(m)

(* The parse bound to the image it reads (the image's n = m): no holder box. The mark sets are bound to
   the first k <= m bytes (the length of the image they were read from). *)
datavtype GlyphMetadataBoundRead(m:int) =
      {k:nat | k <= m} GlyphMetadataBoundAccepted(m) of GlyphMetadataOf(k)
    | GlyphMetadataBoundRejected(m) of OtError

datavtype GlyphMetadataRead =
      GlyphMetadataAccepted of GlyphMetadata
    | GlyphMetadataRejected of OtError
