staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/resources/face_id.sats"

(* The capacity is a count of nodes the caller holds as a natural (a scalar count, a fixture size). *)
fun glyph_run_make{c:nat}(
    font: FaceId,
    glyphs: natLte(65535),
    sourceLength: Nat,
    capacity: int(c)
):<1> GlyphRunCreated
fun glyph_run_reserve{phase:int}(run: GlyphRun(phase), capacity: int):<1> GlyphRunEdit(phase)
fun glyph_run_append(run: GlyphRun(0), seed: GlyphSeed):<1> GlyphRunEdit(0)
fun glyph_run_substitute(run: GlyphRun(0)):<> GlyphRun(1)
fun glyph_run_position(run: GlyphRun(1)):<> GlyphRun(2)
fun glyph_run_freeze(run: GlyphRun(2)):<> GlyphRun(3)
fun glyph_run_query{phase:int}(run: !GlyphRun(phase), node: GlyphLinkId):<1> GlyphView
fun glyph_run_meta{phase:int}(run: !GlyphRun(phase)):<> GlyphRunMeta
fun glyph_run_capacity{phase:int}(run: !GlyphRun(phase)):<> [n:nat] int(n)
fun glyph_run_dispose{phase:int}(run: GlyphRun(phase)):<1> void
(* A lookup transaction may stage structural mutations in a private copy.
   The caller accounts for both live column sets before calling this helper. *)
fun glyph_run_clone{phase:int}(run: !GlyphRun(phase)):<1> GlyphRun(phase)
fun glyph_run_single(run: GlyphRun(1), node: GlyphLinkId, glyph: natLte(65535)):<1> GlyphRunEdit(1)
(* Output is a uint32 glyph-ID slice. All outputs and capacity are checked
   before mutation; a rejected operation returns the unchanged linear run. *)
fun glyph_run_multiple{c:nat}{k:int}(
    run: GlyphRun(1),
    node: GlyphLinkId,
    output: !BufN(c),
    count: int(k)
):<1> GlyphRunEdit(1)
(* Selected nodes are logical-order stable IDs, already filtered by the
   scheduler. Ignored nodes stay in place. Nested owner components are counted. *)
fun glyph_run_ligate{c:nat}{k:int}(
    run: GlyphRun(1),
    nodes: !BufN(c),
    count: int(k),
    glyph: natLte(65535)
):<1> GlyphRunEdit(1)
fun glyph_run_bind_mark(
    run: GlyphRun(1),
    node: GlyphLinkId,
    owner: GlyphLinkId,
    component: Nat
):<1> GlyphRunEdit(1)
fun glyph_run_mark_association{phase:int}(
    run: !GlyphRun(phase),
    node: GlyphLinkId
):<1> GlyphAssociationView
fun glyph_run_set_position(
    run: GlyphRun(2),
    node: GlyphLinkId,
    position: GlyphPosition
):<1> GlyphRunEdit(2)
