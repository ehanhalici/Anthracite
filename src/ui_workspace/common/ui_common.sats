staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"

fun buffer_preserve(b: &Buf >> Buf): void
fun buffer_clear(b: &Buf >> Buf): void
fun buffer_push_byte(b: &Buf >> Buf, v: int): void
fun push_if(b: &Buf >> Buf, go: Toggle, v: int): void
fun buffer_append_string_range(b: &Buf >> Buf, s: string, i: int, n: int): void
fun buffer_append_string(b: &Buf >> Buf, s: string): void
fun buffer_append_string_if(b: &Buf >> Buf, go: Toggle, s: string): void
fun buffer_append_range(dst: &Buf >> Buf, src: !Buf, i: int, n: int): void
fun buffer_append_all(dst: &Buf >> Buf, src: !Buf): void
fun buffer_append_range_if(dst: &Buf >> Buf, src: !Buf, i: int, n: int, go: Toggle): void
fun buffer_append_integer(b: &Buf >> Buf, n: int): void
fun buffer_equal_from(a: !Buf, b: !Buf, i: int): bool
fun buffer_clone(src: !Buf): Buf
fun buffer_c_string(b: !Buf): string
fun ends(b: !Buf, s: string): bool
fun ends_ci(b: !Buf, s: string): bool
fun strip_md_ext(b: &Buf >> Buf): void
fun is_image_path(path: !Buf): bool
(* An image by its extension, or (not a .md file) by its first bytes: a PNG,
   JPEG or BMP signature. Reads the file only in the second case. *)
fun is_image_file(path: !Buf): bool
fun draw_s(f: !Font, r: !Rend, x: int, y: int, s: string, c: uint): void
fun join2(a: !Buf, b: !Buf): Buf
(* The offset just after the last "/", or 0 when the path holds no slash. *)
fun last_slash(path: !Buf): [r:nat] int(r)
fun base_name(path: !Buf, dst: &Buf >> Buf): void
fun base_name_no_md(path: !Buf, dst: &Buf >> Buf): void
fun dirname_of(path: !Buf, dst: &Buf >> Buf): void
fun child_path(dir: !Buf, name: !Buf, dst: &Buf >> Buf): void
fun row_path(text: !Buf, meta: &Buf >> _, row: int, dst: &Buf >> Buf): void
fun has_dot_char(b: !Buf, i: int): bool
fun texture_is_valid(t: uint): bool
(* The kept byte count of the first n bytes; a rejected input (negative n, n beyond the capacity,
   an escape byte) is logged and gives 0. *)
fun filter_text(b: &Buf >> _, n: int): [w:nat] int(w)
fun scan_skip(name: !Buf): bool
typedef TreeRow = @{depth= int, dir= DirMark, text_off= int, text_len= int}
typedef PathRow = @{path_off= int, path_len= int, name_off= int, name_len= int}
(* The metadata row, or None when the table holds no such row: the caller owns the miss. *)
fun meta_quad(meta: &Buf >> _, row: int): Option_vt(@(int, int, int, int))
fun meta_triple(meta: &Buf >> _, row: int): Option_vt(@(int, int, int))
fun tree_meta_row(meta: &Buf >> _, row: int): Option_vt(TreeRow)
fun path_meta_row(meta: &Buf >> _, row: int): Option_vt(PathRow)
(* DirAsk (kind unknown) for a row the table does not hold. *)
fun meta_dir(meta: &Buf >> _, row: int): DirMark
fun meta_depth(meta: &Buf >> _, row: int): Option_vt(int)
fun path_is_dir(path: string): bool
fun child_kind(child: !Buf, skip: Toggle, isdir: DirMark): DirMark

macdef MAX_TREE_ITEMS = 400
macdef MAX_TREE_DEPTH = 6
macdef MAX_SEARCH_HITS = 200
macdef MAX_DIR_ENTRIES = 65536

datatype Sidebar = SideNone | SideFiles | SideSearch | SideConfig
datatype MenuKind = MenuNone | MenuText | MenuImage | MenuFileTree
datatype PromptKind = PromptNone | PromptNewFile | PromptNewFolder | PromptRename
datatype ViewMode = ViewEdit | ViewRead
datatype EditResult = EditNone | EditChanged | EditSubmit | EditCancel
datatype DragKind =
  | DragNone
  | DragTab
  | DragFile
  | DragSplit
  | DragEditor
  | DragDocScroll
  | DragTreeScroll
  | DragEditorPan
  | DragEditorFontSlider
  | DragDocFontSlider

fun is_side_none(x: Sidebar): bool
fun is_side_files(x: Sidebar): bool
fun is_side_search(x: Sidebar): bool
fun is_side_config(x: Sidebar): bool
fun is_menu_none(x: MenuKind): bool
fun is_menu_text(x: MenuKind): bool
fun is_menu_image(x: MenuKind): bool
fun is_menu_filetree(x: MenuKind): bool
fun is_prompt_none(x: PromptKind): bool
fun is_prompt_newfile(x: PromptKind): bool
fun is_prompt_newfolder(x: PromptKind): bool
fun is_prompt_rename(x: PromptKind): bool
fun is_view_edit(x: ViewMode): bool
fun is_view_read(x: ViewMode): bool
fun is_edit_none(x: EditResult): bool
fun is_edit_changed(x: EditResult): bool
fun is_edit_submit(x: EditResult): bool
fun is_edit_cancel(x: EditResult): bool
fun is_drag_none(x: DragKind): bool
fun is_drag_tab(x: DragKind): bool
fun is_drag_file(x: DragKind): bool
fun is_drag_split(x: DragKind): bool
fun is_drag_editor(x: DragKind): bool
fun is_drag_doc_scroll(x: DragKind): bool
fun is_drag_tree_scroll(x: DragKind): bool
fun is_drag_editor_pan(x: DragKind): bool
fun is_drag_editor_font_slider(x: DragKind): bool
fun is_drag_doc_font_slider(x: DragKind): bool
(* 0 = edit, 1 = read: the session file code. *)
fun view_mode_code(v: ViewMode): [c:nat | c <= 1] int(c)
fun view_mode_of_code(n: int): ViewMode
(* At least UI_TOPBAR_HEIGHT / UI_PANE_HEADER_HEIGHT. *)
fun chrome_topbar_h(line_h: int): [h:int | h >= 40] int(h)
fun chrome_hdr_h(line_h: int): [h:int | h >= 32] int(h)








macdef UI_SIDEBAR_WIDTH = 280
macdef UI_SIDEBAR_MIN_WIDTH = 160
macdef UI_SIDEBAR_GRAB_WIDTH = 12
macdef UI_TOPBAR_HEIGHT = 40
macdef UI_PANE_HEADER_HEIGHT = 32
macdef UI_DOC_TOP_Y = 72
macdef UI_TAB_FIXED_WIDTH = 200
macdef UI_TOPBAR_BTN_WIDTH = 96
macdef UI_TOPBAR_ICON_SZ = 32
macdef UI_TOPBAR_ICON_GAP = 4
macdef UI_TOPBAR_LEFT_PAD = 8
macdef UI_MENU_WIDTH = 228
macdef UI_MENU_SUB_MIN_WIDTH = 200
macdef UI_MENU_ITEM_HEIGHT = 34
macdef UI_MENU_PAD_Y = 8
macdef UI_MENU_SEP_H = 9
macdef UI_MENU_PAD_L = 16
macdef UI_MENU_PAD_R = 24
macdef UI_MENU_SUB_PAD_R = 36
macdef UI_TREE_ROW_HEIGHT = 32
macdef UI_TREE_INDENT_PIXELS = 22
macdef UI_TREE_TOP_Y = 72
macdef UI_SCROLLBAR_HIT_WIDTH = 10
macdef UI_SCROLLBAR_DRAW_WIDTH = 6
macdef UI_SCROLLBAR_IDLE_WIDTH = 4
macdef UI_DRAG_THRESHOLD_PIXELS = 5
macdef UI_BREADCRUMB_BTN_WIDTH = 30
macdef UI_BREADCRUMB_BTN_GAP = 4
macdef UI_BREADCRUMB_ARROW_SIZE_PIXELS = 16
macdef UI_DOC_TITLE_TOP_PAD = 28
macdef UI_DOC_TITLE_BOTTOM_PAD = 20
(* The note title is drawn at 7/4 of the document size, one row per wrapped line. *)
macdef UI_DOC_TITLE_SCALE_NUM = 7
macdef UI_DOC_TITLE_SCALE_DEN = 4
(* The scaled draw clamps its pixel size to this window (font_text_scaled_dispatch). *)
macdef UI_DOC_TITLE_PX_MIN = 1
macdef UI_DOC_TITLE_PX_MAX = 96
macdef UI_FONT_PX_MIN = 12
macdef UI_FONT_PX_MAX = 80
macdef UI_CONFIG_UI_FONT_PX = 18
macdef UI_KEYMAP_MAX_SHOW = 14
macdef UI_NAVIGATION_FLASH_NS = 1000000000L
