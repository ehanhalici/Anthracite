#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
staload "mem.sats"
#include "mem_array.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

primplement glyph_position_lookup_graph_row_fits{r,l,w,o,c}(a, b) = let
    prval a1 = mul_add_const{1}(a)
    prval [e:int] rest = mul_istot{l - r - 1,w}()
    prval () = mul_nat_nat_nat(rest)
    prval whole = mul_distribute2(a1, rest)
    prval () = mul_isfun(whole, b)
in
    ()
end

typedef GraphRank(w:int) = GlyphPositionLookupGraphRank(w)
typedef GraphCount(w:int) = GlyphPositionLookupGraphCount(w)

(* The fill of a new rank cell: 0 (rank 0, the value every cell held before ranks were bounded by w) whenever a cell
   exists; with no nodes (w = 0) there are no cells and the fill is only the "not kept" value -1 the type admits. *)
fn rank_fill{w:nat}(w: int(w)):<> GraphRank(w) = if w > 0 then 0 else ~1

(* No lookups and no nodes: every access is reported as outside the map. *)
fn empty():<1> GlyphPositionLookupGraphMap = let
    prval pf = mul_make{0,0}()
in
    GraphMapOf(
        pf | mem_array_make_elt<GlyphLinkId>(g1int2uint_int_size(0), 0),
        mem_array_make_elt<GraphRank(0)>(g1int2uint_int_size(0), rank_fill(0)),
        mem_array_make_elt<GraphCount(0)>(g1int2uint_int_size(0), 0),
        mem_array_make_elt<natLte(1)>(g1int2uint_int_size(0), 0),
        0,
        0
    )
end

(* The cell count must be the product, so a capacity the caller computed differently is rejected as an empty map.
   The product of two sizes is taken in 64 bits; one equal to the int cell count is an int. *)
fn sized{l,w:nat | l <= SZ_MAX; w <= SZ_MAX}(
    lookups: int(l),
    used: int(w),
    cells: int
):<1> GlyphPositionLookupGraphMap = let
    prval pf = mul_make{l,w}()
    prval () = arith_mul_nat_bound{SZ_MAX,SZ_MAX}(pf)
    val wide = llint_mul(g1int2int_int_llint(lookups), g1int2int_int_llint(used))
in
    if wide = llint_of_any_int(cells) then let
        val product = int_of_llint(wide)
    in
        GraphMapOf(
            pf | mem_array_make_elt<GlyphLinkId>(g1int2uint_int_size(product), 0),
            mem_array_make_elt<GraphRank(w)>(g1int2uint_int_size(product), rank_fill(used)),
            mem_array_make_elt<GraphCount(w)>(g1int2uint_int_size(lookups), 0),
            mem_array_make_elt<natLte(1)>(g1int2uint_int_size(product), 0),
            lookups,
            used
        )
    end else
        empty()
end

implement glyph_position_lookup_graph_map_make(lookups, used, cells) = sized(lookups, used, cells)

(* The cell count is the product the map was made with (MUL(l, w, c)), recomputed for the
   release of the three cell arrays. *)
implement glyph_position_lookup_graph_map_dispose(map) = let
    val+ ~GraphMapOf(pf | nodes, ranks, counts, active, l, w) = map
    prval () = mul_nat_nat_nat(pf)
    prval () = mul_elim(pf)
    val cells = l * w
in
    mem_array_free(nodes, i2sz(cells));
    mem_array_free(ranks, i2sz(cells));
    mem_array_free(counts, i2sz(l));
    mem_array_free(active, i2sz(cells))
end

implement glyph_position_lookup_graph_row_start{k,l,w,c}(pf | k, w) = let
    prval pk = mul_make{k,w}()
    prval () = mul_nat_nat_nat(pk)
    prval () = glyph_position_lookup_graph_row_fits(pk, pf)
    prval () = mul_elim(pk)
in
    k * w
end

(* The kept node at sequence s of rank r in the row at o: the row holds count kept nodes of its w, so every
   index below is inside the cells and every word read has its stored range. *)
fn sequenced{c,w,o,r,n:nat | o + w <= c; c <= I32_MAX; r < n; n <= w}{la:addr}(
    nodes: !arrayptr(GlyphLinkId, la, c),
    o: int(o),
    wd: int(w),
    r: int(r),
    n: int(n),
    sequence: int
):<> GlyphLinkId = let
    val s = airlock_int(sequence)
in
    if s < 0 then
        ~1
    else if s >= n - r then
        ~1
    else
        arrayptr_get_at<GlyphLinkId>(nodes, g1int2uint_int_size(o + r + s))
end

(* A lookup of the l rows of the map: present, with its proven row, or absent. *)
typedef Row(l:int) = [b:bool][k:int | (b && k >= 0 && k < l) || (~b && k == 0)] @{
    present = bool(b),
    at = int(k)
}

(* The one gate of a plain lookup id into the rows: negative or past the last row is absent. *)
fn row{l:nat}(l: int(l), lookup: int):<> Row(l) = let
    val k = airlock_int(lookup)
in
    if k < 0 then
        @{present = false, at = 0}
    else if k < l then
        @{present = true, at = k}
    else
        @{present = false, at = 0}
end

fn looked{l,w,c:nat | c <= I32_MAX}{la,lb,ld:addr}(
    pf: MUL(l, w, c) | nodes: !arrayptr(GlyphLinkId, la, c),
    ranks: !arrayptr(GraphRank(w), lb, c),
    counts: !arrayptr(GraphCount(w), ld, l),
    l: int(l),
    lookup: int,
    w: int(w),
    n: GlyphLinkId,
    sequence: int
):<> GlyphLinkId = let
    val r = row(l, lookup)
in
    if not(r.present) then
        ~1
    else if n < 0 then
        ~1
    else if n >= w then
        ~1
    else let
        val k = r.at
        val o = glyph_position_lookup_graph_row_start(pf | k, w)
        val rank = arrayptr_get_at<GraphRank(w)>(ranks, g1int2uint_int_size(o + n))
    in
        if rank < 0 then
            ~1
        else let
            val count = arrayptr_get_at<GraphCount(w)>(counts, g1int2uint_int_size(k))
        in
            if count <= rank then
                ~1
            else
                sequenced(nodes, o, w, rank, count, sequence)
        end
    end
end

implement glyph_position_lookup_graph_map_node(map, lookup, node, sequence) = let
    val+ GraphMapOf(pf | nodes, ranks, counts, active, l, w) = map
in
    looked(pf | nodes, ranks, counts, l, lookup, w, node, sequence)
end

(* The cell of (lookup,node), or ~1 when either is outside the map. *)
fn celled{l,w,c:nat | c <= I32_MAX}{k,n:int | 0 <= k; k < l}(
    pf: MUL(l, w, c) | w: int(w),
    k: int(k),
    n: int(n)
):<> [i:int | i >= ~1; i < c] int(i) =
    if n < 0 then
        ~1
    else if n >= w then
        ~1
    else
        glyph_position_lookup_graph_row_start(pf | k, w) + n

fn cell{l,w,c:nat | c <= I32_MAX}(
    pf: MUL(l, w, c) | l: int(l),
    w: int(w),
    lookup: int,
    node: GlyphLinkId
):<> [i:int | i >= ~1; i < c] int(i) = let
    val r = row(l, lookup)
in
    if not(r.present) then
        ~1
    else
        celled(pf | w, r.at, node)
end

implement glyph_position_lookup_graph_map_enter(map, lookup, node) = let
    val+ GraphMapOf(pf | nodes, ranks, counts, active, l, w) = map
    val i = cell(pf | l, w, lookup, node)
in
    if i < 0 then
        false
    else if arrayptr_get_at<natLte(1)>(active, g1int2uint_int_size(i)) > 0 then
        false
    else let
        val () = arrayptr_set_at<natLte(1)>(active, g1int2uint_int_size(i), 1)
    in
        true
    end
end

implement glyph_position_lookup_graph_map_leave(map, lookup, node) = let
    val+ GraphMapOf(pf | nodes, ranks, counts, active, l, w) = map
    val i = cell(pf | l, w, lookup, node)
in
    if i < 0 then
        false
    else let
        val () = arrayptr_set_at<natLte(1)>(active, g1int2uint_int_size(i), 0)
    in
        true
    end
end
