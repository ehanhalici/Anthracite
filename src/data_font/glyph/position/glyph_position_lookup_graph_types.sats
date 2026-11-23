staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
datatype GlyphPositionLookupGraphState = GraphEnter | GraphActions
datatype GlyphPositionLookupGraphStepKind = GraphCompleted | GraphNested
typedef GlyphPositionLookupGraphStep = @{kind=GlyphPositionLookupGraphStepKind,status=GlyphPositionStatus,
  next=GlyphLinkId,matched=bool,context=OtContextMatch(2)}
typedef GlyphPositionLookupGraphFrame = @{state=GlyphPositionLookupGraphState,lookup=int,node=GlyphLinkId,
  action=int,next=GlyphLinkId,matched=bool,context=OtContextMatch(2)}
datavtype GlyphPositionLookupGraphStack = {n:nat}{l:addr} GlyphPositionLookupGraphStack of
  (arrayptr(GlyphPositionLookupGraphFrame,l,n),int(n),int)
(* The lookup-by-node tables of one pass: l lookups of width w (the used nodes) in row-major cells, c = l*w proven
   once by the MUL witness. nodes/ranks/active hold one word per cell, counts one per lookup; every capacity keeps a
   spare word, so a row start o with o + w <= c addresses its nodes at the linear offset o + node. *)
datavtype GlyphPositionLookupGraphMapOf(int,int,int) = {l,w,c:nat} GraphMapOf(l,w,c) of
  (MUL(l,w,c) | BufN(4*c+4),BufN(4*c+4),BufN(4*l+4),BufN(4*c+4),int(l),int(w))
vtypedef GlyphPositionLookupGraphMap = [l,w,c:nat] GlyphPositionLookupGraphMapOf(l,w,c)
(* Row r < l starts at o = r*w and ends inside the cells. *)
prfun glyph_position_lookup_graph_row_fits{r,l,w,o,c:int | 0 <= r; r < l; 0 <= w}(a: MUL(r,w,o), b: MUL(l,w,c)): [o+w <= c] void
typedef GlyphPositionLookupGraphCapacity = @{status=GlyphPositionStatus,cells=int,frames=int}
datatype GlyphPositionLookupGraphEventKind = GraphContinue | GraphReturned | GraphFault
typedef GlyphPositionLookupGraphEvent = @{kind=GlyphPositionLookupGraphEventKind,depth=int,result=GlyphPairStep}
(* The start of row k, whose end o + w stays inside the cells. *)
fun glyph_position_lookup_graph_row_start{k,l,w,c:nat | k < l}(pf: MUL(l,w,c) | k: int(k),w: int(w)): [o:nat | o+w <= c] int(o)
