fun has_esc_byte(b: !Buf, n: int, i: int): bool =
  if ige(i, n) then false
  else has_esc_loop(b, airlock_span(i, n), i)

fun compact_loop {rem:nat} .<rem>. (b: !Buf, n: int, rem: int(rem), r: int, w: int): int =
  if rem > 0 then let
    val byte = buf_get(b, r)
    val keep = (ige(byte, CHAR_SPACE) andalso ine(byte, CHAR_DEL)) orelse ieq(byte, CHAR_TAB) orelse ieq(byte, CHAR_LF)
  in
    if keep then let
      val () = buf_set(b, w, byte)
    in
      compact_loop(b, n, rem - 1, iadd(r, 1), iadd(w, 1))
    end else compact_loop(b, n, rem - 1, iadd(r, 1), w)
  end
  else w

fun compact_bytes(b: !Buf, n: int, r: int, w: int): int =
  if ige(r, n) then w
  else compact_loop(b, n, airlock_span(r, n), r, w)

implement filter_text(b, n) =
  if has_esc_byte(b, n, 0) then 0
  else compact_bytes(b, n, 0, 0)

implement scan_skip(name) =
  ieq(buf_len(name), 0) orelse ieq(buf_get(name, 0), CHAR_DOT)

(* A row of a 4-word metadata table is checked once (row * 4 + 3 words inside
   the capacity); the four reads are then proven. *)
fun quad_in{n:nat}(m: !BufN(n), row: int): @(int, int, int, int) = let
  val k = airlock_word(imul(row, 4), bufn_capacity(m))
in
  if bufn_capacity(m) >= 4 * k + 16 then
    @(bufn_get32(m, k), bufn_get32(m, k + 1), bufn_get32(m, k + 2), bufn_get32(m, k + 3))
  else @(anth_die_int(), 0, 0, 0)
end

fun triple_in{n:nat}(m: !BufN(n), row: int): @(int, int, int) = let
  val k = airlock_word(imul(row, 3), bufn_capacity(m))
in
  if bufn_capacity(m) >= 4 * k + 12 then @(bufn_get32(m, k), bufn_get32(m, k + 1), bufn_get32(m, k + 2))
  else @(anth_die_int(), 0, 0)
end

implement meta_triple(meta, row) = let
  val () = buf_index_var(meta)
  val q = triple_in(meta, row)
  val () = buf_unindex_var(meta)
in q end

implement meta_quad(meta, row) = let
  val () = buf_index_var(meta)
  val q = quad_in(meta, row)
  val () = buf_unindex_var(meta)
in q end

implement tree_meta_row(meta, row) = let val q = meta_quad(meta, row) in
  @{depth= q.0, dir= dir_mark_of(q.1), text_off= q.2, text_len= q.3} end

implement path_meta_row(meta, row) = let val q = meta_quad(meta, row) in
  @{path_off= q.0, path_len= q.1, name_off= q.2, name_len= q.3} end

implement meta_dir(meta, row) = let val r = tree_meta_row(meta, row) in r.dir end

implement meta_depth(meta, row) = let val r = tree_meta_row(meta, row) in r.depth end

implement meta_text_off(meta, row) = let val r = tree_meta_row(meta, row) in r.text_off end

implement meta_text_len(meta, row) = let val r = tree_meta_row(meta, row) in r.text_len end

implement path_is_dir(path) = ieq(fs_isdir(path), 1)

implement child_kind(child, skip, isdir) =
  if is_on(skip) then DirNo
  else if is_dir_mark(isdir, DirYes) then DirYes
  else if is_dir_mark(isdir, DirNo) then DirNo
  else dir_mark_of(fs_isdir(buffer_c_string(child)))

implement is_side_none(x) = case+ x of
  | SideNone() => true
  | SideFiles() => false
  | SideSearch() => false
  | SideConfig() => false

implement is_side_files(x) = case+ x of
  | SideFiles() => true
  | SideNone() => false
  | SideSearch() => false
  | SideConfig() => false

implement is_side_search(x) = case+ x of
  | SideSearch() => true
  | SideNone() => false
  | SideFiles() => false
  | SideConfig() => false

implement is_side_config(x) = case+ x of
  | SideConfig() => true
  | SideNone() => false
  | SideFiles() => false
  | SideSearch() => false

implement is_menu_none(x) = case+ x of
  | MenuNone() => true
  | MenuText() => false
  | MenuImage() => false
  | MenuFileTree() => false

implement is_menu_text(x) = case+ x of
  | MenuText() => true
  | MenuNone() => false
  | MenuImage() => false
  | MenuFileTree() => false

implement is_menu_image(x) = case+ x of
  | MenuImage() => true
  | MenuNone() => false
  | MenuText() => false
  | MenuFileTree() => false

implement is_menu_filetree(x) = case+ x of
  | MenuFileTree() => true
  | MenuNone() => false
  | MenuText() => false
  | MenuImage() => false

implement is_prompt_none(x) = case+ x of
  | PromptNone() => true
  | PromptNewFile() => false
  | PromptNewFolder() => false
  | PromptRename() => false

implement is_prompt_newfile(x) = case+ x of
  | PromptNewFile() => true
  | PromptNone() => false
  | PromptNewFolder() => false
  | PromptRename() => false

implement is_prompt_newfolder(x) = case+ x of
  | PromptNewFolder() => true
  | PromptNone() => false
  | PromptNewFile() => false
  | PromptRename() => false

implement is_prompt_rename(x) = case+ x of
  | PromptRename() => true
  | PromptNone() => false
  | PromptNewFile() => false
  | PromptNewFolder() => false

implement is_view_edit(x) = case+ x of
  | ViewEdit() => true
  | ViewRead() => false

implement is_view_read(x) = case+ x of
  | ViewRead() => true
  | ViewEdit() => false

implement is_edit_none(x) = case+ x of
  | EditNone() => true
  | EditChanged() => false
  | EditSubmit() => false
  | EditCancel() => false

implement is_edit_changed(x) = case+ x of
  | EditChanged() => true
  | EditNone() => false
  | EditSubmit() => false
  | EditCancel() => false

implement is_edit_submit(x) = case+ x of
  | EditSubmit() => true
  | EditNone() => false
  | EditChanged() => false
  | EditCancel() => false

implement is_edit_cancel(x) = case+ x of
  | EditCancel() => true
  | EditNone() => false
  | EditChanged() => false
  | EditSubmit() => false

fun drag_code(x: DragKind): int = case+ x of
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

implement view_mode_code(v) = case+ v of
  | ViewEdit() => 0
  | ViewRead() => 1

implement view_mode_of_code(n) = if ieq(n, 1) then ViewRead else ViewEdit

implement chrome_topbar_h(line_h) = imax(UI_TOPBAR_HEIGHT, iadd(line_h, 14))
implement chrome_hdr_h(line_h) = imax(UI_PANE_HEADER_HEIGHT, iadd(line_h, 8))
