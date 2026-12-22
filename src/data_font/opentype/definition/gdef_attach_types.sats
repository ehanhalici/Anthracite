staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* One AttachPoint descriptor per AttachList glyph, bound to the first m bytes of the image once, when the
   table is read: its span lies inside them and its k point indices (2 bytes each, after a 2-byte count)
   inside the span, so a point is a proven read. The vacant descriptor (empty span, no points) is the glyph
   the table does not list. *)
typedef GdefAttachPointOf(m:int) = [o,l,k:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    k == 0 || 2 + 2 * k <= l
] @{
    span = OtSpanAt(o, l),
    count = int(k)
}

(* The same descriptor not tied to an image length (what gdef_attach_point answers after it has checked the
   image the list was bound to). *)
typedef GdefAttachPoint = [o,l,k:nat | o + l <= SZ_MAX; k == 0 || 2 + 2 * k <= l] @{
    span = OtSpanAt(o, l),
    count = int(k)
}

(* The table the font does not have (GdefAttachNone, GdefCaretsNone: allocates nothing, every glyph is a
   miss), or the descriptors of the n listed glyphs, and the coverage of the glyphs that have one: bound to the same
   m bytes, with at most n glyphs (t <= n), so the slot a coverage finds is an index of the descriptors. *)
datavtype GdefAttachListOf(int) =
    | {m:nat | m <= SZ_MAX} GdefAttachNone(m) of int(m)
    | {m:nat | m <= SZ_MAX}{n,t:nat | t <= n; n <= SZ_MAX}{l:addr} GdefAttachList(m) of (
          arrayptr(GdefAttachPointOf(m), l, n),
          int(n),
          int(m),
          OtCoverageBoundOf(m, t)
      )

vtypedef GdefAttachList = [m:nat] GdefAttachListOf(m)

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
    value = [v:int | ~32768 <= v; v <= 65535] int(v),
    device = OtSpan
}

(* One LigGlyph descriptor per covered ligature glyph, bound to the first m bytes like an attach point:
   its k caret offsets (2 bytes each, after a 2-byte count) lie inside its span. The vacant one has none. *)
typedef GdefLigGlyphOf(m:int) = [o,l,k:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    k == 0 || 2 + 2 * k <= l
] @{
    span = OtSpanAt(o, l),
    carets = int(k)
}

(* The same descriptor not tied to an image length. *)
typedef GdefLigGlyph = [o,l,k:nat | o + l <= SZ_MAX; k == 0 || 2 + 2 * k <= l] @{
    span = OtSpanAt(o, l),
    carets = int(k)
}

datavtype GdefLigCaretsOf(int) =
    | {m:nat | m <= SZ_MAX} GdefCaretsNone(m) of int(m)
    | {m:nat | m <= SZ_MAX}{n,t:nat | t <= n; n <= SZ_MAX}{l:addr} GdefLigCarets(m) of (
          arrayptr(GdefLigGlyphOf(m), l, n),
          int(n),
          int(m),
          OtCoverageBoundOf(m, t)
      )

vtypedef GdefLigCarets = [m:nat] GdefLigCaretsOf(m)

datavtype GdefLigCaretsRead =
      GdefLigCaretsAccepted of GdefLigCarets
    | GdefLigCaretsRejected of OtError
