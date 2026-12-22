staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"

(* GraphMissing is the frame answered for a depth outside the stack: it is never stored. *)
datatype GlyphPositionLookupGraphState =
      GraphEnter
    | GraphActions
    | GraphMissing

datatype GlyphPositionLookupGraphStepKind =
      GraphCompleted
    | GraphNested

typedef GlyphPositionLookupGraphStep = @{
    kind = GlyphPositionLookupGraphStepKind,
    status = GlyphPositionStatus,
    next = GlyphLinkId,
    matched = bool,
    context = OtContextMatch(2)
}

(* action is the cursor into the matched rule's action records: at most their uint16 count, so the cursor
   after the last record still fits. *)
typedef GlyphPositionLookupGraphFrame = @{
    state = GlyphPositionLookupGraphState,
    lookup = natLte(65535),
    node = GlyphLinkId,
    action = natLte(65535),
    next = GlyphLinkId,
    matched = bool,
    context = OtContextMatch(2)
}

(* The bytes of one frame (the layout of GlyphPositionLookupGraphFrame above, which
   glyph_position_lookup_cases tests against sizeof): the capacity divides a byte budget by two of
   them, a quotient by a positive constant the solver can use. A layout change breaks that test and
   this value is updated by hand. *)
macdef GLYPH_POSITION_LOOKUP_FRAME_BYTES = 64

datavtype GlyphPositionLookupGraphStack =
    {n:nat | n <= SZ_MAX}{x:nat | x <= SZ_MAX}{l:addr} GlyphPositionLookupGraphStack of (
        arrayptr(GlyphPositionLookupGraphFrame, l, n),
        int(n),
        int(x)
    )

(* The lookup-by-node tables of one pass: l lookups of width w (the used nodes) in row-major cells, c = l*w proven
   once by the MUL witness. nodes/ranks/active hold one typed slot per cell, counts one per lookup, so a row start o
   with o + w <= c addresses its nodes at the linear offset o + node and every stored word is read back with its
   range: a node is a link id, a rank lies in -1..w-1 (-1: the node is not kept), a count in 0..w. *)
typedef GlyphPositionLookupGraphRank(w:int) = [r:int | r >= ~1; r < w] int(r)
typedef GlyphPositionLookupGraphCount(w:int) = [k:nat | k <= w] int(k)

(* The l rows of w cells are an int count of cells: every index below them adds without a check. *)
datavtype GlyphPositionLookupGraphMapOf(int,int,int) =
    {l,w,c:nat | c <= I32_MAX}{a,b,d,e:addr} GraphMapOf(l, w, c) of (
        MUL(l, w, c) | arrayptr(GlyphLinkId, a, c),
        arrayptr(GlyphPositionLookupGraphRank(w), b, c),
        arrayptr(GlyphPositionLookupGraphCount(w), d, l),
        arrayptr(natLte(1), e, c),
        int(l),
        int(w)
    )

vtypedef GlyphPositionLookupGraphMap = [l,w,c:nat] GlyphPositionLookupGraphMapOf(l, w, c)

(* Row r < l starts at o = r*w and ends inside the cells. *)
prfun glyph_position_lookup_graph_row_fits{r,l,w,o,c:int | 0 <= r; r < l; 0 <= w}(
    a: MUL(r, w, o),
    b: MUL(l, w, c)
): [o + w <= c] void

(* frames is the stack's frame budget, at least one: a refused capacity (status not PositionReady) carries one
   frame, never allocated. *)
typedef GlyphPositionLookupGraphCapacity = [c:nat | c <= SZ_MAX][f:pos | f <= SZ_MAX] @{
    status = GlyphPositionStatus,
    cells = int(c),
    frames = int(f)
}

datatype GlyphPositionLookupGraphEventKind =
      GraphContinue
    | GraphReturned
    | GraphFault

typedef GlyphPositionLookupGraphEvent = @{
    kind = GlyphPositionLookupGraphEventKind,
    depth = Sz,
    result = GlyphPairStep
}

(* The start of row k, whose end o + w stays inside the cells. *)
fun glyph_position_lookup_graph_row_start{k,l,w,c:nat | k < l; c <= I32_MAX}(
    pf: MUL(l, w, c) | k: int(k),
    w: int(w)
):<> [o:nat | o + w <= c] int(o)
