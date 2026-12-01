staload "mem.sats"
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
   offset words (after the head bytes) inside the span, the coverage bound to the same image. The filler of a
   table array is the vacant one: empty span, no rows. *)
typedef GsubSequenceInfoOf(m:int) = [o,l,h,c:nat | o + l <= m; h + 2 * c <= l] @{
    image = int(m),
    span = OtSpanAt(o, l),
    head = int(h),
    coverage = OtCoverageBound(m),
    count = int(c),
    glyphs = int
}

typedef GsubSequenceInfo = [m:nat] GsubSequenceInfoOf(m)

datavtype GsubSequenceBoundRead(kind:int,m:int) =
    | SequencesBoundAccepted(kind, m) of GsubSequenceInfoOf(m)
    | SequencesBoundRejected(kind, m) of OtError

datavtype GsubSequences(kind:int) =
    {m:nat} GsubSequences(kind) of GsubSequenceInfoOf(m)

datavtype GsubSequencesRead(kind:int) =
    | SequencesAccepted(kind) of GsubSequences(kind)
    | SequencesRejected(kind) of OtError

(* A flat borrowed view; only matched views contain a sequence. Read its glyphs
   only with 0 <= index < count. Alternate sets may contain zero choices. *)
typedef GsubSequenceViewOf(n:int) = @{
    matched = bool,
    span = OtSpan,
    count = int(n)
}

typedef GsubSequenceView = [n:nat] GsubSequenceViewOf(n)
