staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* One AttachPoint descriptor per AttachList glyph: borrowed font span plus
   the checked point count. Descriptors own compact storage, not font bytes.
   The AttachList coverage resolves glyph IDs to descriptor indices. *)
typedef GdefAttachPoint = @{
    span = OtSpan,
    count = int
}

(* Three words per point descriptor; the table capacity c covers n descriptors. *)
datavtype GdefAttachList =
    {c,n:nat | 24 * n <= c} GdefAttachList of (BufN(c), int(n), OtCoverageInfo)

datavtype GdefAttachRead =
      GdefAttachAccepted of GdefAttachList
    | GdefAttachRejected of OtError

datatype GdefCaretKind =
      CaretCoordinate
    | CaretContour
    | CaretDevice
    | CaretInvalid

(* CaretInvalid: no caret at that index, or a record too short for its format. *)
(* A CaretValue: signed design coordinate, a contour point index, or a
   coordinate plus a packed Device correction span borrowed from the font. *)
typedef GdefCaretValue = @{
    kind = GdefCaretKind,
    value = int,
    device = OtSpan
}

(* One LigGlyph descriptor per covered ligature glyph. *)
typedef GdefLigGlyph = @{
    span = OtSpan,
    carets = int
}

(* Three words per LigGlyph descriptor, seven reserved; capacity c covers n of them. *)
datavtype GdefLigCarets =
    {c,n:nat | 28 * n <= c} GdefLigCarets of (BufN(c), int(n), OtCoverageInfo)

datavtype GdefLigCaretsRead =
      GdefLigCaretsAccepted of GdefLigCarets
    | GdefLigCaretsRejected of OtError
