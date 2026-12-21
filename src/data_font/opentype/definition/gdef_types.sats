staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

datatype GdefVersion =
      Gdef10
    | Gdef12
    | Gdef13

datatype GdefGlyphKind =
      GlyphUnclassified
    | GlyphBase
    | GlyphLigature
    | GlyphMark
    | GlyphComponent

typedef GdefHeaderInfo = @{
    span = OtSpan,
    version = GdefVersion,
    classes = OtChild,
    attach = OtChild,
    carets = OtChild,
    markAttach = OtChild,
    markSets = OtChild,
    variations = OtChild
}

datavtype GdefHeaderRead =
      GdefHeaderAccepted of GdefHeaderInfo
    | GdefHeaderRejected of OtError

(* The same header while GDEF is parsed over the image of n bytes: every child inside it. *)
typedef GdefHeaderInfoOf(n:int) = @{
    span = OtSpan,
    version = GdefVersion,
    classes = OtChildOf(n),
    attach = OtChildOf(n),
    carets = OtChildOf(n),
    markAttach = OtChildOf(n),
    markSets = OtChildOf(n),
    variations = OtChildOf(n)
}

datavtype GdefHeaderReadOf(n:int) =
      GdefHeaderAcceptedOf(n) of GdefHeaderInfoOf(n)
    | GdefHeaderRejectedOf(n) of OtError

typedef GdefClassMetadata = @{
    classes = OtClassInfo,
    attachment = OtClassInfo,
    defined = bool,
    attachmentDefined = bool
}

datavtype GdefClassRead =
      GdefClassAccepted of GdefClassMetadata
    | GdefClassRejected of OtError

(* Mark-set descriptors bound to the first m bytes of the image once, at ingestion: one bound coverage per
   set, so a query of a set is a proven read. The table is absent (NoMarks), present with no set
   (EmptyMarks) or holds c > 0 sets. The image length m travels with it for the one comparison that
   re-binds it to the bytes it is read with. *)
datavtype GdefMarkSetsOf(int) =
      {m:nat} GdefNoMarks(m) of int(m)
    | {m:nat} GdefEmptyMarks(m) of int(m)
    | {m,c:nat | c > 0; c <= 65535}{l:addr} GdefMarkSets(m) of (
          arrayptr(OtCoverageBound(m), l, c),
          int(c),
          int(m)
      )

vtypedef GdefMarkSets = [m:nat] GdefMarkSetsOf(m)

datavtype GdefMarksRead =
      GdefMarksAccepted of GdefMarkSets
    | GdefMarksRejected of OtError

(* The same read while the image has n bytes: the sets are bound to the first k <= n bytes of it, so the
   caller needs no comparison to read them with the image. *)
datavtype GdefMarksBoundRead(n:int) =
      {k:nat | k <= n} GdefMarksBoundAccepted(n) of GdefMarkSetsOf(k)
    | GdefMarksBoundRejected(n) of OtError
