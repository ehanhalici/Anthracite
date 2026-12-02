staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"

datatype GsubSingleEncoding =
      GsubDelta
    | GsubArray

(* A single-substitution subtable bound to the first m bytes of its image: the span inside them, the glyph
   array (or none, for a delta) inside the span after the head bytes, the coverage bound to the same image.
   Its query is a proven read with no run-time check against the image. The delta is the signed 16-bit
   word it was read as, so the sum with a glyph ID is a proven int. The subtable that is not there
   (the filler of a table array) has an empty span and no rows. *)
typedef GsubSingleInfoOf(m:int) = [o,l,h,c:nat][d:int |
    o + l <= m;
    o + l <= SZ_MAX;
    h + 2 * c <= l;
    ~32768 <= d;
    d <= 32767
] @{
    span = OtSpanAt(o, l),
    head = int(h),
    coverage = OtCoverageBound(m),
    encoding = GsubSingleEncoding,
    delta = int(d),
    count = int(c),
    glyphs = int
}

datavtype GsubSingleBoundRead(m:int) =
    | SingleBoundAccepted(m) of GsubSingleInfoOf(m)
    | SingleBoundRejected(m) of OtError

(* A payload-validated single-substitution capability, not a complete GSUB table.
   Its owner must retain the same immutable parent font buffer while querying. The box holds the image
   length m it was bound to: a holder that reads with other bytes compares it with theirs once per query. *)
datavtype GsubSingle =
    {m:nat} GsubSingle of (int(m), GsubSingleInfoOf(m))

datavtype GsubSingleRead =
      SingleAccepted of GsubSingle
    | SingleRejected of OtError

typedef GsubSingleResult = @{
    matched = bool,
    glyph = int
}
