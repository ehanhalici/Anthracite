staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"

(* LigatureUnread: a node of the validated table lies outside the run; the pass reports GlyphPassReference. *)
datatype GlyphLigatureKind =
      LigatureCompound
    | LigatureBaseMarks
    | LigatureMarks
    | LigatureUnread

datatype GlyphLigatureAffinity =
      LigatureCompatible
    | LigatureIncompatible
    | LigatureAffinityCapacity

(* The matched entries of the glyph and node tables: at least the first glyph, at most the q slots. *)
typedef GlyphLigatureInput(q:int) = [k:pos | k <= q] @{
    count = int(k),
    status = GlyphPassStatus
}

typedef GlyphLigatureMerge = @{
    status = GlyphPassStatus,
    meta = GlyphRunMeta
}

typedef GlyphLigatureStep(n:int) = @{
    next = GlyphLink(n),
    matched = bool,
    status = GlyphPassStatus
}

(* nodes is a table of c bytes, glyphs and weights are columns of d entries, each holding q entries (4*q <= c, q <= d); the
   node count is parsed once per match against q (1 <= k <= q) and every walk over them is then proven. *)
fun glyph_ligature_input
    {nb:nat}
    {n,c,d:nat}
    {q:pos | q <= 65535; 4 * q <= c; q <= d}
    {gm:nat | gm <= nb}
(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    flags: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection,
    node: GlyphNode(n),
    maximum: Nat,
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    slots: int(q),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphLigatureInput(q)
fun glyph_ligature_kind{n,c:nat}{k:pos | 4 * k <= c}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k)
):<> GlyphLigatureKind
fun glyph_ligature_affinity{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    flags: OtLookupFlags,
    set: natLte(65535),
    first: GlyphNode(n),
    candidate: GlyphNode(n),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphLigatureAffinity
fun glyph_ligature_weights{n,c,d:nat}{k:pos | 4 * k <= c; k <= d}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k),
    weights: !arrayptr(GlyphComponents, d)
):<1> bool
fun glyph_ligature_bind{n,c,d:nat}{k:pos | 4 * k <= c; k <= d}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    count: int(k)
):<1> bool
fun glyph_ligature_merge{n,c,d:nat}{k:pos | 4 * k <= c; k <= d}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    count: int(k),
    glyph: natLte(65535),
    kind: GlyphLigatureKind
):<1> GlyphLigatureMerge
fun glyph_ligature_step
    {nb:nat}
    {n,k,c,d:nat}
    {q:pos | q <= 65535; 4 * q <= c; q <= d}
    {gm,tm:nat | gm <= nb; tm <= nb}
(
    b: !BufN(nb),
    t: !OtLigationTables(tm, k, k),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    f: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection,
    node: GlyphNode(n),
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphLigatureStep(n)
