implement scan_skip(name) = buf_len(name) = 0 orelse buf_byte_is(name, 0, CHAR_DOT)

(* The number of whole rows the capacity holds bounds the row, so the words of a row below it are
   proven; a row the table does not hold is not found. *)
implement meta_at(m, row) = let
    val rows = arith_ndiv(bufn_capacity(m), 16)
in
    if row < rows then row else ~1
end

(* The one gate of a stored depth: a row whose depth is outside 0..MAX_TREE_DEPTH is no tree row. *)
fn depth_read{d:int}(depth: int(d)):<> DepthRead =
    if depth < 0 then
        @{found = false, depth = 0}
    else if depth <= MAX_TREE_DEPTH then
        @{found = true, depth = depth}
    else
        @{found = false, depth = 0}

fn no_part():<> PartRead = @{found = false, off = 0, len = 0}

fn part_read{o,l:int}(off: int(o), len: int(l)):<> PartRead =
    if off < 0 then
        @{found = false, off = 0, len = 0}
    else if len < 0 then
        @{found = false, off = 0, len = 0}
    else if off > SZ_MAX_VALUE then
        @{found = false, off = 0, len = 0}
    else if len > SZ_MAX_VALUE then
        @{found = false, off = 0, len = 0}
    else
        @{found = true, off = off, len = len}

fn tree_row_in{n:nat}(m: !BufN(n), row: MetaRow):<1> Option_vt(TreeRow) = let
    val r = meta_at(m, row)
in
    if r < 0 then
        None_vt()
    else let
        val d = depth_read(bufn_get32(m, 4 * r))
        val text = part_read(bufn_get32(m, 4 * r + 2), bufn_get32(m, 4 * r + 3))
    in
        if d.found andalso text.found then
            Some_vt(@{
                depth = d.depth,
                dir = dir_mark_of(bufn_get32(m, 4 * r + 1)),
                text_off = text.off,
                text_len = text.len
            })
        else
            None_vt()
    end
end

implement tree_meta_row(meta, row) = let
    val () = buf_index_var(meta)
    val found = tree_row_in(meta, row)
    val () = buf_unindex_var(meta)
in
    found
end

fn path_row_in{n:nat}(m: !BufN(n), row: MetaRow):<> Option_vt(PathRow) = let
    val r = meta_at(m, row)
in
    if r < 0 then
        None_vt()
    else let
        val path = part_read(bufn_get32(m, 4 * r), bufn_get32(m, 4 * r + 1))
        val name = part_read(bufn_get32(m, 4 * r + 2), bufn_get32(m, 4 * r + 3))
    in
        if path.found andalso name.found then
            Some_vt(@{
                path_off = path.off,
                path_len = path.len,
                name_off = name.off,
                name_len = name.len
            })
        else
            None_vt()
    end
end

implement path_meta_row(meta, row) = let
    val () = buf_index_var(meta)
    val found = path_row_in(meta, row)
    val () = buf_unindex_var(meta)
in
    found
end

fn tree_path_in{n:nat}(m: !BufN(n), row: MetaRow):<> PartRead = let
    val r = meta_at(m, row)
in
    if r < 0 then
        no_part()
    else
        part_read(bufn_get32(m, 4 * r + 2), bufn_get32(m, 4 * r + 3))
end

implement tree_meta_path(meta, row) = let
    val () = buf_index_var(meta)
    val part = tree_path_in(meta, row)
    val () = buf_unindex_var(meta)
in
    part
end

(* A row the table does not hold is DirAsk: its kind is unknown, neither a
   directory nor a file. *)
fn dir_in{n:nat}(m: !BufN(n), row: MetaRow):<1> DirMark = let
    val r = meta_at(m, row)
in
    if r < 0 then
        DirAsk
    else
        dir_mark_of(bufn_get32(m, 4 * r + 1))
end

implement meta_dir(meta, row) = let
    val () = buf_index_var(meta)
    val mark = dir_in(meta, row)
    val () = buf_unindex_var(meta)
in
    mark
end

fn depth_in{n:nat}(m: !BufN(n), row: MetaRow):<> DepthRead = let
    val r = meta_at(m, row)
in
    if r < 0 then
        @{found = false, depth = 0}
    else
        depth_read(bufn_get32(m, 4 * r))
end

implement meta_depth(meta, row) = let
    val () = buf_index_var(meta)
    val depth = depth_in(meta, row)
    val () = buf_unindex_var(meta)
in
    depth
end

implement is_side_none(x) =
    case+ x of
    | SideNone() => true
    | SideFiles() => false
    | SideSearch() => false

implement is_side_files(x) =
    case+ x of
    | SideFiles() => true
    | SideNone() => false
    | SideSearch() => false

implement is_side_search(x) =
    case+ x of
    | SideSearch() => true
    | SideNone() => false
    | SideFiles() => false

implement is_menu_none(x) =
    case+ x of
    | MenuNone() => true
    | MenuText() => false
    | MenuImage() => false
    | MenuFileTree() => false

implement is_prompt_none(x) =
    case+ x of
    | PromptNone() => true
    | PromptNewFile() => false
    | PromptNewFolder() => false
    | PromptRename() => false

implement is_prompt_newfile(x) =
    case+ x of
    | PromptNewFile() => true
    | PromptNone() => false
    | PromptNewFolder() => false
    | PromptRename() => false

implement is_prompt_newfolder(x) =
    case+ x of
    | PromptNewFolder() => true
    | PromptNone() => false
    | PromptNewFile() => false
    | PromptRename() => false

implement is_prompt_rename(x) =
    case+ x of
    | PromptRename() => true
    | PromptNone() => false
    | PromptNewFile() => false
    | PromptNewFolder() => false

implement is_view_edit(x) =
    case+ x of
    | ViewEdit() => true
    | ViewRead() => false

implement is_view_read(x) =
    case+ x of
    | ViewRead() => true
    | ViewEdit() => false

implement is_edit_none(x) =
    case+ x of
    | EditNone() => true
    | EditChanged() => false
    | EditSubmit() => false
    | EditCancel() => false
    | EditCopied() => false
    | EditCut() => false
    | EditPaste() => false

implement is_edit_changed(x) =
    case+ x of
    | EditChanged() => true
    | EditCut() => true
    | EditNone() => false
    | EditSubmit() => false
    | EditCancel() => false
    | EditCopied() => false
    | EditPaste() => false

implement is_edit_submit(x) =
    case+ x of
    | EditSubmit() => true
    | EditNone() => false
    | EditChanged() => false
    | EditCancel() => false
    | EditCopied() => false
    | EditCut() => false
    | EditPaste() => false

implement is_edit_cancel(x) =
    case+ x of
    | EditCancel() => true
    | EditNone() => false
    | EditChanged() => false
    | EditSubmit() => false
    | EditCopied() => false
    | EditCut() => false
    | EditPaste() => false

implement is_edit_clip_filled(x) =
    case+ x of
    | EditCopied() => true
    | EditCut() => true
    | EditNone() => false
    | EditChanged() => false
    | EditSubmit() => false
    | EditCancel() => false
    | EditPaste() => false

implement is_edit_paste(x) =
    case+ x of
    | EditPaste() => true
    | EditNone() => false
    | EditChanged() => false
    | EditSubmit() => false
    | EditCancel() => false
    | EditCopied() => false
    | EditCut() => false

fn drag_code(x: DragKind):<> natLte(11) =
    case+ x of
    | DragNone() => 0
    | DragTab() => 1
    | DragFile() => 2
    | DragSplit() => 3
    | DragEditor() => 4
    | DragDocScroll() => 5
    | DragTreeScroll() => 6
    | DragEditorPan() => 7
    | DragEditorFontSlider() => 8
    | DragDocFontSlider() => 9
    | DragSearchScroll() => 10
    | DragSettingsScroll() => 11

implement is_drag_none(x) = drag_code(x) = 0

implement is_drag_tab(x) = drag_code(x) = 1

implement is_drag_file(x) = drag_code(x) = 2

implement is_drag_split(x) = drag_code(x) = 3

implement is_drag_doc_scroll(x) = drag_code(x) = 5

implement is_drag_tree_scroll(x) = drag_code(x) = 6

implement is_drag_editor_font_slider(x) = drag_code(x) = 8

implement is_drag_doc_font_slider(x) = drag_code(x) = 9

implement is_drag_search_scroll(x) = drag_code(x) = 10

implement is_drag_settings_scroll(x) = drag_code(x) = 11

implement view_mode_code(v) =
    case+ v of
    | ViewEdit() => 0
    | ViewRead() => 1

implement tree_sort_code(s) =
    case+ s of
    | SortNameAsc() => 0
    | SortNameDesc() => 1
    | SortModifiedNew() => 2
    | SortModifiedOld() => 3
    | SortCreatedNew() => 4
    | SortCreatedOld() => 5

implement tree_sort_of_code(n) =
    case+ n of
    | 1 => SortNameDesc
    | 2 => SortModifiedNew
    | 3 => SortModifiedOld
    | 4 => SortCreatedNew
    | 5 => SortCreatedOld
    | _ => SortNameAsc

implement chrome_topbar_h(line_h) = let
    val want = line_h + 14
in
    if want > UI_TOPBAR_HEIGHT then
        want
    else
        UI_TOPBAR_HEIGHT
end

implement chrome_hdr_h(line_h) = let
    val want = line_h + 8
in
    if want > UI_PANE_HEADER_HEIGHT then
        want
    else
        UI_PANE_HEADER_HEIGHT
end
