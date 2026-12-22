staload "foundation/arith.sats"
staload "data_font/glyph/run/glyph_run_types.sats"

(* true: the rows of count nodes fit the storage limit, so count is a size. *)
fun glyph_storage_capacity{n:nat}(count: int(n)):<1> [b:bool | ~b || n <= SZ_MAX] bool(b)
fun glyph_storage_make{n:nat | n <= SZ_MAX}(count: int(n)):<1> GlyphStorage(n)
fun glyph_storage_count{n:nat}(s: !GlyphStorage(n)):<> [n <= SZ_MAX] int(n)
(* Range gate for an id: an in-range id comes back with its proof i < n; never aborts. *)
fun glyph_storage_node{n:nat}{i:int}(s: !GlyphStorage(n), node: int(i)):<> GlyphNodeOf(n, i)
(* Same gate for a link-shaped id: -1 is the end of a list, anything else must be a node below n. *)
fun glyph_storage_link{n:nat}(s: !GlyphStorage(n), id: GlyphLinkId):<> GlyphLinkRef(n)
fun glyph_storage_core{n:nat}(s: !GlyphStorage(n), index: GlyphNode(n)):<> GlyphCore
fun glyph_storage_links{n:nat}(s: !GlyphStorage(n), index: GlyphNode(n)):<> GlyphStoredLinks(n)
fun glyph_storage_position{n:nat}(s: !GlyphStorage(n), index: GlyphNode(n)):<> GlyphPosition
fun glyph_storage_set_core{n:nat}(
    s: !GlyphStorage(n),
    index: GlyphNode(n),
    value: GlyphCore
):<!wrt> void
fun glyph_storage_set_links{n:nat}(
    s: !GlyphStorage(n),
    index: GlyphNode(n),
    value: GlyphStoredLinks(n)
):<!wrt> void
fun glyph_storage_set_position{n:nat}(
    s: !GlyphStorage(n),
    index: GlyphNode(n),
    value: GlyphPosition
):<!wrt> void
(* Copies every row; the target must be at least as large as the source (n <= m). *)
fun glyph_storage_copy{n,m:nat | n <= m}(
    source: !GlyphStorage(n),
    target: !GlyphStorage(m)
):<!wrt> void
fun glyph_storage_dispose{n:nat}(s: GlyphStorage(n)):<1> void
fun glyph_core_empty():<> GlyphCore
fun glyph_links_empty{n:nat}():<> GlyphStoredLinks(n)
fun glyph_position_empty():<> GlyphPosition
