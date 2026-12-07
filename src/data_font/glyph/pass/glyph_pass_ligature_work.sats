staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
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

typedef GlyphLigatureInput = @{
    count = int,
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

(* nodes and weights are BufN tables of c / d bytes; the node count is parsed once per match
   (1 <= k, 4*k <= c, 4*k <= d) and every walk over them is then proven. *)
fun glyph_ligature_input{nb:nat}{n,c:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    node: GlyphNode(n),
    maximum: int,
    glyphs: !BufN(c),
    nodes: !BufN(c),
    remaining: &int >> _
): GlyphLigatureInput
fun glyph_ligature_kind{n,c:nat}{k:pos | 4 * k <= c}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k)
): GlyphLigatureKind
fun glyph_ligature_affinity{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    flags: OtLookupFlags,
    set: int,
    first: GlyphNode(n),
    candidate: GlyphNode(n),
    remaining: &int >> _
): GlyphLigatureAffinity
fun glyph_ligature_weights{n,c,d:nat}{k:pos | 4 * k <= c; 4 * k <= d}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k),
    weights: !BufN(d)
): bool
fun glyph_ligature_bind{n,c,d:nat}{k:pos | 4 * k <= c; 4 * k <= d}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    weights: !BufN(d),
    count: int(k)
): bool
fun glyph_ligature_merge{n,c,d:nat}{k:pos | 4 * k <= c; 4 * k <= d}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    weights: !BufN(d),
    count: int(k),
    glyph: natLte(65535),
    kind: GlyphLigatureKind
): GlyphLigatureMerge
fun glyph_ligature_step{nb:nat}{n,k,c,d:nat}{gm,tm:nat | gm <= nb; tm <= nb}(
    b: !BufN(nb),
    t: !OtLigationTables(tm, k, k),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    node: GlyphNode(n),
    glyphs: !BufN(c),
    nodes: !BufN(c),
    weights: !BufN(d),
    remaining: &int >> _
): GlyphLigatureStep(n)
fun glyph_ligature_walk{nb:nat}{n,k,c,d:nat}{gm,tm:nat | gm <= nb; tm <= nb}(
    b: !BufN(nb),
    t: !OtLigationTables(tm, k, k),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    glyphs: !BufN(c),
    nodes: !BufN(c),
    weights: !BufN(d),
    visited: &int >> _,
    matches: &int >> _
): GlyphPassStatus
fun glyph_ligature_apply{nb:nat}{n,k:nat}{gm,tm:nat | gm <= nb; tm <= nb}(
    b: !BufN(nb),
    t: !OtLigationTables(tm, k, k),
    maximum: int,
    m: !GlyphMetadataOf(gm),
    phase: GlyphRunPhase(1),
    meta: &GlyphRunMeta,
    s: GlyphStorage(n),
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPassResult(1)
fun glyph_ligature_check{gm:nat}(
    m: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta,
    glyphs: int,
    f: OtLookupFlags,
    set: int,
    count: natLte(65535)
): GlyphPassStatus
