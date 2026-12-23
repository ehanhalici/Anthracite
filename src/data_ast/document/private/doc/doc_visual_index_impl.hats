(* The first bottom the index does not hold. *)
macdef VISUAL_BOTTOM_MAX = 2147483647

(* The bottom of node i of nn goes to place i. A bottom is a document coordinate and a place holds an
   int: from the first node whose bottom passes 2^31 - 1 on (the bottoms only grow) no node is
   indexed, which is reported, and doc_visual_node_bottom reports found=false for them. Returns the
   count of indexed nodes. *)
fun visual_prefix{n,t:nat}{b,i:nat | n <= b; b <= DOC_NODE_MAX; i <= n}{l:addr} .<n-i>. (
    d: !DocOf(n, t),
    bottoms: !arrayptr(Nat, l, b),
    nn: int(n),
    i: int(i),
    previous: Nat
):<1> [j:nat | j <= n] int(j) =
    if i < nn then let
        val reach = doc_node_top_at(d, i) + doc_node_extent_at(d, i)
    in
        if reach <= llint_of_int(VISUAL_BOTTOM_MAX) then let
            val bottom = max(previous, int_of_llint(reach))
            val () = arrayptr_set_at_gint<Nat>(bottoms, i, bottom)
        in
            visual_prefix(d, bottoms, nn, i + 1, bottom)
        end else let
            val () = doc_report(d, ReportTableRejected("visual_index", "beyond_int", "node", i))
        in
            i
        end
    end else
        i

(* The index of every node, in room for them all. *)
fn bottoms_filled{n,t:nat}(d: !DocOf(n, t)):<1> NodeBottoms = let
    val nn = doc_node_count(d)
    val held = mem_array_make_elt<Nat>(i2sz(nn), 0)
    val indexed = visual_prefix(d, held, nn, 0, 0)
in
    BOTTOMS(held, nn, indexed)
end

(* The room of the index before is used again when it holds the nodes. *)
fn bottoms_refilled{n,t:nat}(d: !DocOf(n, t), bottoms: NodeBottoms):<1> NodeBottoms =
    case+ bottoms of
    | ~BottomsNone() => bottoms_filled(d)
    | @BOTTOMS(held, room, indexed) => let
            val nn = doc_node_count(d)
        in
            if nn <= room then let
                val filled = visual_prefix(d, held, nn, 0, 0)
                val () = indexed := filled
                prval () = fold@(bottoms)
            in
                bottoms
            end else let
                prval () = fold@(bottoms)
                val () = node_bottoms_free(bottoms)
            in
                bottoms_filled(d)
            end
        end

fun visual_index{nD1,tD1:nat}(d: !DocOf(nD1, tD1), rows: !VisualRows):<1> void = let
    val+ @VisualRows(t, m, l, data, n, k, plans) = rows
    val+ @ROW_COLUMN(held, room, bottoms) = data
    val before = bottoms
    val () = bottoms := bottoms_refilled(d, before)
    prval () = fold@(data)
    prval () = fold@(rows)
in
end

fun visual_reindex{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    state: Option_vt(VisualRows)
):<1> Option_vt(VisualRows) =
    case+ state of
    | ~None_vt() => None_vt()
    | ~Some_vt(rows) => let
            val () = visual_index(d, rows)
        in
            Some_vt(rows)
        end

implement doc_visual_index(d) = let
    val state = doc_visual_take(d)
    val () = doc_count(d, CountVisualIndexBuilds())
    val updated = visual_reindex(d, state)
in
    doc_visual_put(d, updated)
end

(* Not found for a node the index does not hold. *)
fn bottom_at(bottoms: !NodeBottoms, index: Nat):<!ntm> WordRead =
    case+ bottoms of
    | BottomsNone() => @{found = false, value = 0}
    | BOTTOMS(held, _, indexed) =>
        if index < indexed then let
            val bottom = arrayptr_get_at_gint<Nat>(held, index)
        in
            @{found = true, value = bottom}
        end else
            @{found = false, value = 0}

fn visual_bottom{b:bool}(state: !option_vt(VisualRows, b), index: Nat):<!ntm> WordRead =
    case+ state of
    | None_vt() => @{found = false, value = 0}
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, k, plans) = rows
            val+ ROW_COLUMN(_, _, bottoms) = data
        in
            bottom_at(bottoms, index)
        end

implement doc_visual_node_bottom(d, index) =
    case+ d of
    | @DOC(s) => let
            val bottom = visual_bottom(s.visual, index)
            prval () = fold@(d)
        in
            bottom
        end
