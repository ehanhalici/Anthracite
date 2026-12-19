macdef GEOMETRY_NODE_WORDS = 1
macdef GEOMETRY_NODE_AUX = 0

fun capture_geometry_nodes{n,t:nat | n <= DOC_NODE_MAX}{c,i:nat | 4 * n <= c; i <= n} .<n-i>. (
    d: !DocOf(n, t),
    snapshot: !BufN(c),
    nn: int(n),
    i: int(i)
):<!ntm,!wrt> void =
    if i < nn then let
        val () = bufn_set32(snapshot, i, doc_node_aux_at(d, i))
    in
        capture_geometry_nodes(d, snapshot, nn, i + 1)
    end else
        ()

fun restore_geometry_nodes{n,t:nat | n <= DOC_NODE_MAX}{c,i:nat | 4 * n <= c; i <= n} .<n-i>. (
    d: !DocOf(n, t),
    snapshot: !BufN(c),
    nn: int(n),
    i: int(i)
):<!ntm,!wrt> void =
    if i < nn then let
        val () = node_put_at(d, i, 10, bufn_get32(snapshot, i))
    in
        restore_geometry_nodes(d, snapshot, nn, i + 1)
    end else
        ()

fun geometry_snapshot{n,t:nat | n <= DOC_NODE_MAX}(
    d: !DocOf(n, t),
    nn: int(n)
):<1> BufN(4 * n + 4) = let
    val snapshot = bufn_make{4 * n + 4}(4 * nn + 4)
    val () = capture_geometry_nodes(d, snapshot, nn, 0)
in
    snapshot
end

implement doc_geometry_take(d) = let
    val nn = doc_node_count(d)
    val snapshot = geometry_snapshot(d, nn)
    val+ @DOC(s) = d
    val layout = s.lay
    val visual = s.visual
    val version = s.ver
    val () = s.lay := layout_open()
    val () = s.visual := None_vt()
    (* The edit record belongs to the layout taken away: a layout under the swap is full. *)
    val () = s.edit_base := ~1
    val () = s.edit_ver := ~1
    prval () = fold@(d)
in
    DocGeometry(layout, visual, snapshot, nn, version)
end

fun geometry_install{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    layout: Buf,
    visual: Option_vt(VisualRows),
    version: DocCounter
):<1> void = let
    val+ @DOC(s) = d
    val old_layout = s.lay
    val old_visual = s.visual
    val () = s.lay := layout
    val () = s.visual := visual
    val () = s.ver := version
    (* The restored layout and version predate any record made under the swap: none applies. *)
    val () = s.edit_base := ~1
    val () = s.edit_ver := ~1
    val () = layout_dispose(old_layout)
    val () = visual_release(old_visual)
in
    fold@(d)
end

implement doc_geometry_put(d, geometry) = let
    val+ ~DocGeometry(layout, visual, snapshot, count, version) = geometry
in
    if count = doc_node_count(d) then let
        val () = restore_geometry_nodes(d, snapshot, count, 0)
        val () = bufn_free(snapshot)
        val () = geometry_install(d, layout, visual, version)
    in
        true
    end else let
        val () = layout_dispose(layout)
        val () = visual_release(visual)
        val () = bufn_free(snapshot)
    in
        false
    end
end

implement doc_geometry_dispose(geometry) = let
    val+ ~DocGeometry(layout, visual, snapshot, count, version) = geometry
    val () = layout_dispose(layout)
    val () = visual_release(visual)
in
    bufn_free(snapshot)
end

implement doc_geometry_key(geometry) = let
    val+ DocGeometry(layout, visual, snapshot, count, version) = geometry
in
    case+ visual of
    | None_vt() => None_vt()
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, key, plans) = rows
        in
            Some_vt(key)
        end
end

fun visual_geometry_bytes{b:bool}(visual: !option_vt(VisualRows, b)):<1> MemBytes =
    case+ visual of
    | None_vt() => 0LL
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, key, plans) = rows
        in
            mem_bytes_add(
                mem_bytes_add(mem_bytes_of_size(buf_cap(t)), mem_bytes_of_size(buf_cap(m))),
                mem_bytes_add(
                    mem_bytes_add(
                        mem_bytes_of_size(buf_cap(l)),
                        mem_bytes_of_size(bufn_capacity(data))
                    ),
                    visual_plans_bytes(plans)
                )
            )
        end

implement doc_geometry_bytes(geometry) = let
    val+ DocGeometry(layout, visual, snapshot, count, version) = geometry
in
    mem_bytes_add(
        mem_bytes_add(
            mem_bytes_of_size(buf_cap(layout)),
            mem_bytes_of_size(bufn_capacity(snapshot))
        ),
        visual_geometry_bytes(visual)
    )
end

implement doc_set_view_range(d, start, finish) =
    case+ d of
    | @DOC(s) => let
            val len = gap_len(s.gap)
            (* clamp: the view start is clipped to the text window [0, length] *)
            val () = s.view_start := max(0, min(start, len))
            val () = s.view_finish := max(s.view_start, min(finish, len))
        in
            fold@(d)
        end

implement doc_view_range(d) =
    case+ d of
    | @DOC(s) => let
            val len = gap_len(s.gap)
            val range = @{
                start = s.view_start,
                finish = if s.view_finish < 0 then len else s.view_finish
            }
            prval () = fold@(d)
        in
            range
        end

implement doc_parse_generation(d) =
    case+ d of
    | @DOC(s) => let
            val generation = stored_nat("parse_generation", s.parse_generation)
            prval () = fold@(d)
        in
            generation
        end

implement doc_get_wrap(d) = let
    val wrap = airlock_int(doc_layout_cached_wrap(d))
in
    if wrap > 0 then wrap else 80
end
