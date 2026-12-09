implement scan_skip(name) = ieq(buf_len(name), 0) orelse buf_byte_is(name, 0, CHAR_DOT)

(* A row of a metadata table: the number of whole rows the capacity holds bounds the row, so the
   words of a row below it are proven; a row the table does not hold is not found. *)
fun quad_in{n:nat}(m: !BufN(n), row: int): MetaWords = let
    val [r:int] r = airlock_int(row)
    val rows = ndiv_g1int_int1(bufn_capacity(m), 16)
in
    if r >= 0 then (
        if r < rows then
            @{
                found = true,
                w0 = bufn_get32(m, 4 * r),
                w1 = bufn_get32(m, 4 * r + 1),
                w2 = bufn_get32(m, 4 * r + 2),
                w3 = bufn_get32(m, 4 * r + 3)
            }
        else
            @{found = false, w0 = 0, w1 = 0, w2 = 0, w3 = 0}
    ) else
        @{found = false, w0 = 0, w1 = 0, w2 = 0, w3 = 0}
end

fun triple_in{n:nat}(m: !BufN(n), row: int): Option_vt(@(int, int, int)) = let
    val [r:int] r = airlock_int(row)
    val rows = ndiv_g1int_int1(bufn_capacity(m), 12)
in
    if r >= 0 then (
        if r < rows then
            Some_vt(@(bufn_get32(m, 3 * r), bufn_get32(m, 3 * r + 1), bufn_get32(m, 3 * r + 2)))
        else
            None_vt()
    ) else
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

implement meta_quad(meta, row) = let
    val q = meta_words(meta, row)
in
    if q.found then
        Some_vt(@(q.w0, q.w1, q.w2, q.w3))
    else
        None_vt()
end

implement tree_meta_row(meta, row) = let
    val q = meta_words(meta, row)
in
    if q.found then
        Some_vt(@{depth = q.w0, dir = dir_mark_of(q.w1), text_off = q.w2, text_len = q.w3})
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

implement meta_depth(meta, row) = let
    val q = meta_words(meta, row)
in
    if q.found then Some_vt(q.w0) else None_vt()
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

implement is_menu_text(x) =
    case+ x of
    | MenuText() => true
    | MenuNone() => false
    | MenuImage() => false
    | MenuFileTree() => false

implement is_menu_image(x) =
    case+ x of
    | MenuImage() => true
    | MenuNone() => false
    | MenuText() => false
    | MenuFileTree() => false

implement is_menu_filetree(x) =
    case+ x of
    | MenuFileTree() => true
    | MenuNone() => false
    | MenuText() => false
    | MenuImage() => false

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

fun drag_code(x: DragKind): int =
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

implement is_drag_editor(x) = ieq(drag_code(x), 4)

implement is_drag_doc_scroll(x) = ieq(drag_code(x), 5)

implement is_drag_tree_scroll(x) = ieq(drag_code(x), 6)

implement is_drag_editor_pan(x) = ieq(drag_code(x), 7)

implement is_drag_editor_font_slider(x) = ieq(drag_code(x), 8)

implement is_drag_doc_font_slider(x) = ieq(drag_code(x), 9)

implement is_drag_search_scroll(x) = ieq(drag_code(x), 10)

implement is_drag_settings_scroll(x) = ieq(drag_code(x), 11)

implement view_mode_code(v) =
    case+ v of
    | ViewEdit() => 0
    | ViewRead() => 1

implement view_mode_of_code(n) = if ieq(n, 1) then ViewRead else ViewEdit

implement tree_sort_code(s) =
    case+ s of
    | SortNameAsc() => 0
    | SortNameDesc() => 1
    | SortModifiedNew() => 2
    | SortModifiedOld() => 3
    | SortCreatedNew() => 4
    | SortCreatedOld() => 5

implement tree_sort_of_code(n) =
    if ieq(n, 1) then
        SortNameDesc
    else if ieq(n, 2) then
        SortModifiedNew
    else if ieq(n, 3) then
        SortModifiedOld
    else if ieq(n, 4) then
        SortCreatedNew
    else if ieq(n, 5) then
        SortCreatedOld
    else
        SortNameAsc

implement chrome_topbar_h(line_h) = let
    val want = airlock_int(iadd(line_h, 14))
in
    if want > UI_TOPBAR_HEIGHT then
        want
    else
        UI_TOPBAR_HEIGHT
end

implement chrome_hdr_h(line_h) = let
    val want = airlock_int(iadd(line_h, 8))
in
    if want > UI_PANE_HEADER_HEIGHT then
        want
    else
        UI_PANE_HEADER_HEIGHT
end
