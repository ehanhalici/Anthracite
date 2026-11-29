staload "data_font/opentype/tables/opentype_types.sats"

datatype GposMarkFields =
      MarkRecordFields
    | AttachmentFields

(* a = glyph count of the mark coverage = rows of the mark anchor cache; g = glyph count of the
   target coverage = base/ligature rows. *)
typedef GposMarkInfoOf(a:int,g:int) = @{
    marks = OtCoverageInfoOf(a),
    targets = OtCoverageInfoOf(g),
    markArray = OtSpan,
    targetArray = OtSpan,
    classes = int,
    markCount = int,
    targetCount = int,
    glyphs = Nat
}

typedef GposMarkInfo = [a,g:nat] GposMarkInfoOf(a, g)

datavtype GposMarkHeaderRead =
      MarkHeaderAccepted of GposMarkInfo
    | MarkHeaderRejected of OtError
