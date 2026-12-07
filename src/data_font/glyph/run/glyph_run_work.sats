staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/glyph/run/glyph_run_types.sats"

fun glyph_run_expansion_meta(
    meta: &GlyphRunMeta,
    node: int,
    last: GlyphLinkId,
    added: Nat
): GlyphRunMeta
(* The counters of a run after the row node was appended and linked last. *)
fun glyph_run_meta_appended(
    meta: GlyphRunMeta,
    node: GlyphLinkId,
    properties: GlyphSourceProperties
): GlyphRunMeta
(* A node is live when it is in range, below meta.used and not vacant/removed; the result carries the proof i < n. *)
fun glyph_run_live{n:nat}(s: !GlyphStorage(n), meta: &GlyphRunMeta, node: int): GlyphNodeRef(n)
fun glyph_run_glyph(meta: &GlyphRunMeta, glyph: natLte(65535)): bool
fun glyph_run_seed(meta: &GlyphRunMeta, seed: GlyphSeed): bool
fun glyph_run_seed_core(seed: GlyphSeed): GlyphCore
fun glyph_run_new_glyph(core: &GlyphCore, glyph: natLte(65535)): GlyphCore
fun glyph_run_multiple_core(
    core: &GlyphCore,
    glyph: natLte(65535),
    index: int,
    count: int
): GlyphCore
fun glyph_run_new_mask(core: &GlyphCore, mask: uint): GlyphCore
fun glyph_run_new_cluster(core: &GlyphCore, cluster: Nat): GlyphCore
(* Called only after ordered-node selection has proved the complete interval. *)
fun glyph_run_cluster_merge{n,c:nat}{k:pos | 4 * k <= c}(
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    count: int(k)
): bool
fun glyph_run_previous{n:nat}(s: !GlyphStorage(n), node: GlyphLink(n), previous: GlyphLink(n)): void
fun glyph_run_next{n:nat}(s: !GlyphStorage(n), node: GlyphLink(n), next: GlyphLink(n)): void
fun glyph_run_initial{n:nat}(
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    core: &GlyphCore,
    previous: GlyphLink(n),
    next: GlyphLink(n)
): void
(* The glyph-ID table holds count words in 4*count <= c bytes (parsed once by glyph_run_multiple). Each word is
   accepted only as a glyph of the run (0 <= w < meta.glyphs). Replaces node's glyph by the first word and inserts
   count-1 fresh nodes after it, at rows start .. start+count-2 (they must fit: start+count-1 <= n), from the
   other words; answers the last node of the sequence. A rejected word answers false and leaves every node of the
   run unchanged (the rows already written lie beyond meta.used and are unreachable). *)
fun glyph_run_insert{n,c,u:nat}{k:pos | 4 * k <= c; u + k - 1 <= n}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    core: &GlyphCore,
    start: int(u),
    node: GlyphNode(n),
    next: GlyphLink(n),
    output: !BufN(c),
    count: int(k)
): @(bool, GlyphLink(n))
(* The node table is a BufN of c bytes holding count node ids (4*count <= c); the caller parses the count once. *)
fun glyph_run_selection{n,c,k:nat | 4 * k <= c}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    count: int(k)
): GlyphEditStatus
fun glyph_run_merge{n,c:nat | c <= SZ_MAX}{k:pos | 4 * k <= c}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    count: int(k),
    glyph: natLte(65535)
): GlyphMetaOutcome

datatype GlyphMergeKind =
      MergeLigature
    | MergeAssociation

fun glyph_run_merge_counted{n,c,d:nat}{k:pos | 4 * k <= c; 4 * k <= d}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    weights: !BufN(d),
    count: int(k),
    glyph: natLte(65535),
    kind: GlyphMergeKind
): GlyphMetaOutcome
fun glyph_run_attachment_check{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: int,
    p: GlyphPosition
): GlyphAttachmentCheck
fun glyph_run_association{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: int
): GlyphAssociationView
