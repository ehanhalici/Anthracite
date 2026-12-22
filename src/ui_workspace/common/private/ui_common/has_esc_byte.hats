implement scan_skip(name) = ieq(buf_len(name), 0) orelse buf_byte_is(name, 0, CHAR_DOT)

(* A row of a metadata table, indexed once as the 32-bit int it is (llint_of_any_int): the number
   of whole rows the capacity holds bounds the row, so the words of a row below it are proven; a
   row the table does not hold is not found. *)
fn quad_in{n:nat}(m: !BufN(n), row: int):<> MetaWords = let
    val r = int_of_llint(llint_of_any_int(row))
    val rows = arith_ndiv(bufn_capacity(m), 16)
in
    if r < 0 then
        @{found = false, w0 = 0, w1 = 0, w2 = 0, w3 = 0}
    else if r < rows then
        @{
            found = true,
            w0 = bufn_get32(m, 4 * r),
            w1 = bufn_get32(m, 4 * r + 1),
            w2 = bufn_get32(m, 4 * r + 2),
            w3 = bufn_get32(m, 4 * r + 3)
        }
    else
        @{found = false, w0 = 0, w1 = 0, w2 = 0, w3 = 0}
end

fn triple_in{n:nat}(m: !BufN(n), row: int):<> Option_vt(@(int, int, int)) = let
    val r = int_of_llint(llint_of_any_int(row))
    val rows = arith_ndiv(bufn_capacity(m), 12)
in
    if r < 0 then
        None_vt()
    else if r < rows then
        Some_vt(@(bufn_get32(m, 3 * r), bufn_get32(m, 3 * r + 1), bufn_get32(m, 3 * r + 2)))
    else
        None_vt()
end

implement meta_triple(meta, row) = let
    val () = buf_index_var(meta)
    val q = triple_in(meta, row)
    val () = buf_unindex_var(meta)
in
    q
end

implement meta_words(meta, row) = let
    val () = buf_index_var(meta)
    val q = quad_in(meta, row)
    val () = buf_unindex_var(meta)
in
    q
end

(* The one gate of a stored depth: a row whose depth is outside 0..MAX_TREE_DEPTH is no tree row. *)
fn depth_read(q: MetaWords):<> DepthRead = let
    val depth = q.w0
in
    if not(q.found) then
        @{found = false, depth = 0}
    else if depth < 0 then
        @{found = false, depth = 0}
    else if depth <= MAX_TREE_DEPTH then
        @{found = true, depth = depth}
    else
        @{found = false, depth = 0}
end

implement tree_meta_row(meta, row) = let
    val q = meta_words(meta, row)
    val d = depth_read(q)
in
    if d.found then
        Some_vt(@{depth = d.depth, dir = dir_mark_of(q.w1), text_off = q.w2, text_len = q.w3})
    else
        None_vt()
end

implement path_meta_row(meta, row) = let
    val q = meta_words(meta, row)
in
    if q.found then
        Some_vt(@{path_off = q.w0, path_len = q.w1, name_off = q.w2, name_len = q.w3})
    else
        None_vt()
end

(* A row the table does not hold is DirAsk: its kind is unknown, neither a
   directory nor a file. *)
implement meta_dir(meta, row) = let
    val q = meta_words(meta, row)
in
    if q.found then dir_mark_of(q.w1) else DirAsk
end

implement meta_depth(meta, row) = depth_read(meta_words(meta, row))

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

implement is_drag_none(x) = ieq(drag_code(x), 0)

implement is_drag_tab(x) = ieq(drag_code(x), 1)

implement is_drag_file(x) = ieq(drag_code(x), 2)

implement is_drag_split(x) = ieq(drag_code(x), 3)

implement is_drag_doc_scroll(x) = ieq(drag_code(x), 5)

implement is_drag_tree_scroll(x) = ieq(drag_code(x), 6)

implement is_drag_editor_font_slider(x) = ieq(drag_code(x), 8)

implement is_drag_doc_font_slider(x) = ieq(drag_code(x), 9)

implement is_drag_search_scroll(x) = ieq(drag_code(x), 10)

implement is_drag_settings_scroll(x) = ieq(drag_code(x), 11)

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
