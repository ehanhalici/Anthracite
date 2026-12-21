staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* Indexed by whether the subtable stores a glyph array. *)
datatype GsubSingleEncoding(bool) =
      GsubDelta(false)
    | GsubArray(true)

(* A single-substitution subtable bound to the first m bytes of its image: the span inside them, the glyph
   array (or none, for a delta) inside the span after the head bytes, the coverage bound to the same image.
   Its query is a proven read with no run-time check against the image. The delta is the signed 16-bit
   word it was read as, so the sum with a glyph ID is a proven int. The subtable that is not there
   (the filler of a table array) has an empty span and no rows. An array holds one glyph per covered
   glyph: the parse compared the coverage total t with the array count c, so a covered slot (below t)
   is a row of the array by the type. *)
typedef GsubSingleInfoOf(m:int) = [o,l,h,c,t:nat][e:bool][d:int |
    o + l <= m;
    o + l <= SZ_MAX;
    h + 2 * c <= l;
    ~e || c == t;
    ~32768 <= d;
    d <= 32767
] @{
    span = OtSpanAt(o, l),
    head = int(h),
    coverage = OtCoverageBoundOf(m, t),
    encoding = GsubSingleEncoding(e),
    delta = int(d),
    count = int(c),
    glyphs = OtGlyphCount
}

datavtype GsubSingleBoundRead(m:int) =
    | SingleBoundAccepted(m) of GsubSingleInfoOf(m)
    | SingleBoundRejected(m) of OtError

(* The glyph of a match is a glyph id (below 65536); that of a miss is the glyph asked about, whatever it was. *)
typedef GsubSingleResult = [b:bool][g:int | ~b || (0 <= g && g <= 65535)] @{
    matched = bool(b),
    glyph = int(g)
}
