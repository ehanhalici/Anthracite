staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/glyph/run/glyph_run_types.sats"

(* The sum of two counts, held at SZ_MAX. *)
fun glyph_count_sum(a: Sz, b: Sz):<> Sz
(* A component count read from a table of weights, held to 0 .. GLYPH_COMPONENT_LIMIT. *)
fun glyph_components_of(v: I32):<> GlyphComponents
(* The components a node weighs in a ligature: its own count when it owns one, else one. *)
fun glyph_component_weight(core: GlyphCore):<> GlyphComponents
(* The sum of two component counts, held at GLYPH_COMPONENT_LIMIT. *)
fun glyph_components_sum(a: GlyphComponents, b: GlyphComponents):<> GlyphComponents
fun glyph_run_expansion_meta(
    meta: &GlyphRunMeta,
    node: GlyphLinkId,
    last: GlyphLinkId,
    added: Sz
):<1> GlyphRunMeta
(* The counters of a run after the row node was appended and linked last. *)
fun glyph_run_meta_appended(
    meta: GlyphRunMeta,
    node: GlyphLinkId,
    properties: GlyphSourceProperties
):<1> GlyphRunMeta
(* A node is live when it is in range, below meta.used and not vacant/removed; the result carries the proof i < n. *)
fun glyph_run_live{n:nat}{i:int}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: int(i)
):<1> GlyphNodeOf(n, i)
fun glyph_run_glyph(meta: &GlyphRunMeta, glyph: natLte(65535)):<1> bool
fun glyph_run_seed(meta: &GlyphRunMeta, seed: GlyphSeed):<1> bool
fun glyph_run_seed_core(seed: GlyphSeed):<> GlyphCore
fun glyph_run_new_glyph(core: &GlyphCore, glyph: natLte(65535)):<> GlyphCore
fun glyph_run_multiple_core(
    core: &GlyphCore,
    glyph: natLte(65535),
    index: GlyphComponents,
    count: [k:pos] int(k)
):<1> GlyphCore
fun glyph_run_new_mask(core: &GlyphCore, mask: uint):<> GlyphCore
fun glyph_run_new_cluster(core: &GlyphCore, cluster: Nat):<> GlyphCore
(* Called only after ordered-node selection has proved the complete interval. *)
fun glyph_run_cluster_merge{n,c:nat}{k:pos | 4 * k <= c}(
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    count: int(k)
):<1> bool
fun glyph_run_previous{n:nat}(
    s: !GlyphStorage(n),
    node: GlyphLink(n),
    previous: GlyphLink(n)
):<!wrt> void
fun glyph_run_next{n:nat}(s: !GlyphStorage(n), node: GlyphLink(n), next: GlyphLink(n)):<!wrt> void
fun glyph_run_initial{n:nat}(
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    core: &GlyphCore,
    previous: GlyphLink(n),
    next: GlyphLink(n)
):<!wrt> void
(* The glyph-ID table holds count words in 4*count <= c bytes (parsed once by glyph_run_multiple). Each word is
   accepted only as a glyph of the run (0 <= w < meta.glyphs). Replaces node's glyph by the first word and inserts
   count-1 fresh nodes after it, at rows start .. start+count-2 (they must fit: start+count-1 <= n), from the
   other words; answers the last node of the sequence. A rejected word answers false and leaves every node of the
   run unchanged (the rows already written lie beyond meta.used and are unreachable). *)
fun glyph_run_insert{n,c,u:nat}{k:pos | 4 * k <= c; k <= GLYPH_RUN_OUTPUT_MAX; u + k - 1 <= n}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    core: &GlyphCore,
    start: int(u),
    node: GlyphNode(n),
    next: GlyphLink(n),
    output: !BufN(c),
    count: int(k)
):<1> @(bool, GlyphLink(n))
(* The node table is a BufN of c bytes holding count node ids (4*count <= c); the caller parses the count once. *)
fun glyph_run_selection{n,c,k:nat | 4 * k <= c}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    count: int(k)
):<1> GlyphEditStatus
fun glyph_run_merge{n,c:nat | c <= SZ_MAX}{k:pos | 4 * k <= c}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    count: int(k),
    glyph: natLte(65535)
):<1> GlyphMetaOutcome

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
):<1> GlyphMetaOutcome
fun glyph_run_attachment_check{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphLinkId,
    p: GlyphPosition
):<1> GlyphAttachmentCheck
fun glyph_run_association{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphLinkId
):<1> GlyphAssociationView
