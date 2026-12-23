staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* GsubDeletion reads a Multiple subtable with empty sequences allowed (OpenType prohibits them;
   HarfBuzz applies one as a deletion), every other check unchanged. It only tells a deleting
   lookup from a malformed one; its kind (0) is no GSUB lookup type, so no substitution pass
   accepts what it reads. *)
datatype GsubSequenceDomain(int) =
      GsubMultiple(2)
    | GsubAlternate(3)
    | GsubDeletion(0)

(* A sequence-set subtable bound to the first m bytes of its image (image = m): its span inside them, the
   offset words (after the head bytes) inside the span, the coverage bound to the same image. The coverage
   total is the set count (a parse fact), so the slot of a covered glyph is a set: a proven read. The
   filler of a table array is the vacant one: empty span, no rows. *)
typedef GsubSequenceInfoAt(m:int,c:int) = [o,l,h:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    c >= 0;
    h + 2 * c <= l
] @{
    image = int(m),
    span = OtSpanAt(o, l),
    head = int(h),
    coverage = OtCoverageBoundOf(m, c),
    count = int(c),
    glyphs = OtGlyphCount
}

typedef GsubSequenceInfoOf(m:int) = [c:nat] GsubSequenceInfoAt(m, c)

typedef GsubSequenceInfo = [m:nat] GsubSequenceInfoOf(m)

datavtype GsubSequenceBoundRead(kind:int,m:int) =
    | SequencesBoundAccepted(kind, m) of GsubSequenceInfoOf(m)
    | SequencesBoundRejected(kind, m) of OtError

(* How a query of a sequence set ended: the glyph has a sequence, it has none, or the image read with does not
   hold the sequence of the validated table. The index says whether a sequence was found. *)
datatype GsubSequenceFoundOf(bool) =
    | SequenceMatched(true)
    | SequenceMissed(false)
    | SequenceOutside(false)

(* A flat borrowed view of the n glyphs of a sequence, after its count word, inside the first m bytes of the
   image: a glyph below the count is a proven read. Only a matched view contains a sequence; an alternate set may
   contain zero choices. The count is a uint16. *)
typedef GsubSequenceViewIn(m:int,n:int) = [f:bool][o,l:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    0 <= n;
    n <= 65535;
    n == 0 || 2 + 2 * n <= l;
    f || n == 0
] @{
    found = GsubSequenceFoundOf(f),
    span = OtSpanAt(o, l),
    count = int(n)
}

typedef GsubSequenceViewOf(m:int) = [n:nat] GsubSequenceViewIn(m, n)

(* The glyph chosen from an alternate set; without a choice it is the glyph asked for. *)
typedef GsubAlternateResult = [f:bool][g:int | ~f || (0 <= g && g <= 65535)] @{
    found = GsubSequenceFoundOf(f),
    glyph = int(g)
}
