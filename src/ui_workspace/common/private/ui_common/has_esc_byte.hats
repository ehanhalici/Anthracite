(* The scratch holds n raw bytes the C side wrote (its logical length is not
   set), so the escape scan runs on the capacity-indexed view. *)
fun has_esc_run{m:nat}{n,i:nat | n <= m; i <= n} .<n-i>. (b: !BufN(m), n: int(n), i: int(i)): bool =
  if i >= n then false
  else if ieq(bufn_get(b, i), CHAR_ESC) then true
  else has_esc_run(b, n, i + 1)

(* Keep tab, newline and printable bytes of the first n bytes, in place. The
   indexed view makes the read index r and the write index w <= r static facts.
   An n beyond the capacity is rejected like an escape byte (result 0). *)
fun compact_loop{m:nat}{n,r,w:nat | n <= m; w <= r; r <= n} .<n-r>. (
  b: !BufN(m), n: int(n), r: int(r), w: int(w)
) : [w2:nat] int(w2) =
  if r < n then let
    val byte = bufn_get(b, r)
    val keep = (ige(byte, CHAR_SPACE) andalso ine(byte, CHAR_DEL)) orelse ieq(byte, CHAR_TAB) orelse ieq(byte, CHAR_LF)
  in
    if keep then let
      val () = bufn_set(b, w, byte)
    in
      compact_loop(b, n, r + 1, w + 1)
    end else compact_loop(b, n, r + 1, w)
  end
  else w

(* A rejected input (negative or beyond the capacity: the C side reported it, or an
   escape byte) is logged and yields the empty result 0, never a clamped count. *)
fun compact_in{m:nat}(b: !BufN(m), n0: int): [w:nat] int(w) = let
  val n = airlock_int(n0)
  val cap = bufn_capacity(b)
in
  if n >= 0 then
    (if n <= cap then
      (if has_esc_run(b, n, 0) then let val () = println! ("event=filter_text status=rejected reason=escape_byte length=", n0) in 0 end
       else compact_loop(b, n, 0, 0))
     else let val () = println! ("event=filter_text status=rejected reason=beyond_capacity length=", n0) in 0 end)
  else let val () = println! ("event=filter_text status=rejected reason=negative_length length=", n0) in 0 end
end

implement filter_text(b, n) = let
  val () = buf_index_var(b)
  val w = compact_in(b, n)
  val () = buf_unindex_var(b)
in w end

implement scan_skip(name) =
  ieq(buf_len(name), 0) orelse buf_byte_is(name, 0, CHAR_DOT)

(* A row of a metadata table: plain branches against the number of whole rows the
   capacity holds prove the words of the row; a row the table does not hold is
   None, so the caller handles the miss. *)
fun quad_in{n:nat}(m: !BufN(n), row: int): Option_vt(@(int, int, int, int)) = let
  val [r:int] r = airlock_int(row)
  val cap = bufn_capacity(m)
in
  if r >= 0 then
    (if 16 * r + 16 <= cap then
      Some_vt(@(bufn_get32(m, 4 * r), bufn_get32(m, 4 * r + 1), bufn_get32(m, 4 * r + 2), bufn_get32(m, 4 * r + 3)))
     else None_vt())
  else None_vt()
end

fun triple_in{n:nat}(m: !BufN(n), row: int): Option_vt(@(int, int, int)) = let
  val [r:int] r = airlock_int(row)
  val cap = bufn_capacity(m)
in
  if r >= 0 then
    (if 12 * r + 12 <= cap then
      Some_vt(@(bufn_get32(m, 3 * r), bufn_get32(m, 3 * r + 1), bufn_get32(m, 3 * r + 2)))
     else None_vt())
  else None_vt()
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

implement tree_meta_row(meta, row) = case+ meta_quad(meta, row) of
  | ~Some_vt(q) => Some_vt(@{depth= q.0, dir= dir_mark_of(q.1), text_off= q.2, text_len= q.3})
  | ~None_vt() => None_vt()

implement path_meta_row(meta, row) = case+ meta_quad(meta, row) of
  | ~Some_vt(q) => Some_vt(@{path_off= q.0, path_len= q.1, name_off= q.2, name_len= q.3})
  | ~None_vt() => None_vt()

(* A row the table does not hold is DirAsk: its kind is unknown, neither a
   directory nor a file. *)
implement meta_dir(meta, row) = case+ meta_quad(meta, row) of
  | ~Some_vt(q) => dir_mark_of(q.1)
  | ~None_vt() => DirAsk

implement meta_depth(meta, row) = case+ meta_quad(meta, row) of
  | ~Some_vt(q) => Some_vt(q.0)
  | ~None_vt() => None_vt()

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

implement chrome_topbar_h(line_h) = let
  val want = airlock_int(iadd(line_h, 14))
in if want > UI_TOPBAR_HEIGHT then want else UI_TOPBAR_HEIGHT end

implement chrome_hdr_h(line_h) = let
  val want = airlock_int(iadd(line_h, 8))
in if want > UI_PANE_HEADER_HEIGHT then want else UI_PANE_HEADER_HEIGHT end
