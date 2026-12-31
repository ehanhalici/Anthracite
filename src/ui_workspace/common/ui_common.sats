staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "flag.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"

fun buffer_preserve(b: &Buf >> Buf):<> void
fun buffer_clear(b: &Buf >> Buf):<!wrt> void
fun buffer_push_byte(b: &Buf >> Buf, v: natLt(256)):<1> void
fun push_if(b: &Buf >> Buf, go: Toggle, v: natLt(256)):<1> void
fun buffer_append_string(b: &Buf >> Buf, s: string):<1> void
fun buffer_append_string_if(b: &Buf >> Buf, go: Toggle, s: string):<1> void
(* Every byte of src. *)
fun buffer_append_all(dst: &Buf >> Buf, src: !Buf):<1> void
(* The bytes of src from offset i on: none when it ends before i. *)
fun buffer_append_rest(dst: &Buf >> Buf, src: !Buf, i: Nat):<1> void

(* What the append of a range did. A range is an offset and a length kept apart from the text they
   were taken of (the words of a table, the ends of a scan), so whether the text holds it is tested
   where it is read, and one it does not hold is the caller's to handle. *)
datatype RangeCopy =
    | RangeCopied
    | RangeOutside

(* The len bytes at off of src; RangeOutside, with dst as it was, when they are not all bytes of
   src. No byte is asked of an empty range, so it is inside any text. *)
fun buffer_append_sized{o,l:int}(
    dst: &Buf >> Buf,
    src: !Buf,
    off: int(o),
    len: int(l)
):<1> RangeCopy
(* The decimal digits of n, any int. *)
fun buffer_append_integer{v:int}(b: &Buf >> Buf, n: int(v)):<1> void
fun buffer_equal_from{i:nat}(a: !Buf, b: !Buf, i: int(i)):<1> bool
fun buffer_clone(src: !Buf):<1> Buf
fun buffer_c_string(b: !Buf):<!wrt> string
(* Whether the bytes of b end with s (ends_ci: ASCII case ignored); a suffix longer than b does
   not end it. *)
fun ends{m:nat}(b: !Buf, s: string(m)):<1> bool
fun ends_ci{m:nat}(b: !Buf, s: string(m)):<1> bool
fun strip_md_ext(b: &Buf >> Buf):<1> void
fun is_image_path(path: !Buf):<1> bool
(* An image by its extension, or (not a .md file) by its first bytes: a PNG, JPEG or BMP
   signature. The core reads no bytes: image_by_name decides by the name (Some(true) for an
   image extension, Some(false) for a .md file or an empty path); when it cannot (None) the
   shell answers NeedNoteState(path, true) and image_by_state decides by the signature. *)
fun image_by_name(path: !Buf):<1> Option_vt(bool)
fun image_by_state(path: !Buf, s: NoteState):<1> bool
fun draw_s(f: !Font, r: !Rend, x: DrawPlace, y: DrawPlace, s: string, c: uint):<1> void
fun join2(a: !Buf, b: !Buf):<1> Buf
(* A buffer for a bytes, b bytes and spare more: the sum of two sizes fits an int; past SZ_MAX
   buf_make ends the process whether the spare is added or not, so it is added below it only. *)
fun buffer_make_for(a: Sz, b: Sz, spare: [k:nat | k <= 8] int(k)):<1> Buf
(* A buffer for n bytes and spare more, at least least bytes: what buf_make(max(least, n + spare))
   asked for when the sum fits; past SZ_MAX buf_make ends the process for n alone. *)
fun buffer_make_spare{v:int}{k,m:nat | k <= m; m <= 16}(
    n: int(v),
    spare: int(k),
    least: int(m)
):<1> Buf
(* The offset just after the last "/", or 0 when the path holds no slash. *)
fun last_slash(path: !Buf):<> [r:nat] int(r)
fun base_name(path: !Buf, dst: &Buf >> Buf):<1> void
fun base_name_no_md(path: !Buf, dst: &Buf >> Buf):<1> void
fun dirname_of(path: !Buf, dst: &Buf >> Buf):<1> void
fun child_path(dir: !Buf, name: !Buf, dst: &Buf >> Buf):<1> void

(* A row of a metadata table, or ~1 when a caller has none. The table's end is tested where the row
   is read (meta_at): a row at or past it is not found. *)
typedef MetaRow = [r:int | ~1 <= r] int(r)

(* The path of a row: read into dst, or dst left empty because the table holds no such row, or
   because the row's range is no range of the text. *)
datatype RowPath =
    | RowPathRead
    | RowPathNone
    | RowPathBroken

fun row_path(text: !Buf, meta: &Buf >> _, row: MetaRow, dst: &Buf >> Buf):<1> RowPath
fun has_dot_char_at{i:int}(b: !Buf, i: int(i)):<> bool
fun scan_skip(name: !Buf):<1> bool

(* How deep a row sits in the tree: the scan lists at most this many directory levels. *)
stadef TREE_DEPTH_MAX = 6
typedef TreeDepth = [d:nat | d <= TREE_DEPTH_MAX] int(d)

(* A row of the tree table: its depth, its kind and where its path lies in the names. A row whose
   words are no such values is no tree row. *)
typedef TreeRow = @{
    depth = TreeDepth,
    dir = DirMark,
    text_off = Sz,
    text_len = Sz
}

(* A row of the vault table: where its path and its name lie in their texts. *)
typedef PathRow = @{
    path_off = Sz,
    path_len = Sz,
    name_off = Sz,
    name_len = Sz
}

(* The row as a row of the table m, or ~1 when the table does not hold it: the words of a row found
   are then proven reads, and its reader parses each as it reads it. *)
fun meta_at{n:nat}(
    m: !BufN(n),
    row: MetaRow
):<> [r:int | ~1 <= r; 16 * r + 16 <= n; 16 * r + 16 <= SZ_MAX] int(r)

(* Where a part of a text lies: two words that are both sizes, or no part (found is false). *)
typedef PartRead = [b:bool] @{
    found = bool(b),
    off = Sz,
    len = Sz
}

(* The metadata row, or None when the table holds no such row: the caller owns the miss. *)
fun tree_meta_row(meta: &Buf >> _, row: MetaRow):<1> Option_vt(TreeRow)
fun path_meta_row(meta: &Buf >> _, row: MetaRow):<> Option_vt(PathRow)
(* Where the path of a tree row lies in the names: found is false for a row the table does not hold,
   or whose words are no part of a text. *)
fun tree_meta_path(meta: &Buf >> _, row: MetaRow):<> PartRead
(* DirAsk (kind unknown) for a row the table does not hold. *)
fun meta_dir(meta: &Buf >> _, row: MetaRow):<1> DirMark

(* The depth of a tree row read without a box: found is false for a row the table does not hold (or
   one whose depth is no depth, as tree_meta_row). *)
typedef DepthRead = [b:bool] @{
    found = bool(b),
    depth = TreeDepth
}

fun meta_depth(meta: &Buf >> _, row: Nat):<> DepthRead

(* Rows of the file tree. Directories are listed above files, so a cap that is too small
   would cut the files of the root first. *)
macdef MAX_TREE_ITEMS = 4000
macdef MAX_TREE_DEPTH = 6
macdef MAX_DIR_ENTRIES = 65536

datatype Sidebar =
      SideNone
    | SideFiles
    | SideSearch

datatype MenuKind =
      MenuNone
    | MenuText
    | MenuImage
    | MenuFileTree

datatype PromptKind =
      PromptNone
    | PromptNewFile
    | PromptNewFolder
    | PromptRename

datatype ViewMode =
      ViewEdit
    | ViewRead

(* The order of the entries of one directory in the file tree. Directories always come
   before files; the order applies inside each of the two groups. *)
datatype TreeSort =
    | SortNameAsc
    | SortNameDesc
    | SortModifiedNew
    | SortModifiedOld
    | SortCreatedNew
    | SortCreatedOld

(* The settings window's choices, kept in config.json beside the fonts, the sizes and the
   tree order. Each is a number inside its own range (a switch is 0 or 1); opt_* describe
   one, so that reading, writing, drawing and stepping all walk the same list. No range goes past
   OPT_VALUE_MAX, so a step from a choice, or twice one, stays inside an int. *)
stadef OPT_VALUE_MAX = 3000

typedef OptValue = [v:nat | v <= OPT_VALUE_MAX] int(v)

datatype Opt =
    | OptAutosaveOn
    | OptAutosave
    | OptWorkers
    | OptSearch
    | OptWrap
    | OptTabCache
    | OptClosedMax
    | OptClosedMb
    | OptTreeRow
    | OptTreeIndent
    | OptTipMs
    | OptMergeScale
    | OptMergeContext
    | OptIndent
    | OptPageLines
    | OptWheelPx
    | OptWheelRows
    | OptDoubleClick
    | OptTraceFrames
    | OptTraceMetrics
    | OptJitter
    | OptCounters
    | OptWrapColumns
    | OptCursorShape
    | OptPeekLines
    | OptPeekColumns

(* The editor's text column, in zero-glyph advances. The upper bound keeps the column's pixel
   width (columns times one advance, at most PX_MAX) inside an int; the wrap estimate of the
   layout (WrapCols) covers the same range. *)
stadef TEXT_COLUMNS_MIN = 40
stadef TEXT_COLUMNS_MAX = 120

macdef TEXT_COLUMNS_DEFAULT = 100
macdef TEXT_COLUMNS_MIN_VALUE = 40
macdef TEXT_COLUMNS_MAX_VALUE = 120

typedef TextColumns = [c:int | TEXT_COLUMNS_MIN <= c; c <= TEXT_COLUMNS_MAX] int(c)

(* The rows a link's note preview shows at most (its box's height in line heights). The upper
   bound keeps the box's height (rows times a line height, at most PX_MAX) inside an int. *)
stadef PEEK_LINES_MIN = 10
stadef PEEK_LINES_MAX = 80

macdef PEEK_LINES_DEFAULT = 40
macdef PEEK_LINES_MIN_VALUE = 10
macdef PEEK_LINES_MAX_VALUE = 80

typedef PeekLines = [l:int | PEEK_LINES_MIN <= l; l <= PEEK_LINES_MAX] int(l)

(* The width of a link's note preview, in zero-glyph advances (its own choice, apart from the
   editor's text column). The upper bound is the text column's: the box's pixel width stays
   inside an int. *)
stadef PEEK_COLUMNS_MIN = 30
stadef PEEK_COLUMNS_MAX = 120

macdef PEEK_COLUMNS_DEFAULT = 50
macdef PEEK_COLUMNS_MIN_VALUE = 30
macdef PEEK_COLUMNS_MAX_VALUE = 120

typedef PeekColumns = [c:int | PEEK_COLUMNS_MIN <= c; c <= PEEK_COLUMNS_MAX] int(c)

(* The spaces one indent level takes (the range of OptIndent). *)
typedef IndentSpaces = [s:int | 1 <= s; s <= 8] int(s)

(* The caret's shape: a thin bar, or a block as wide as the character under it. *)
datatype CaretShape =
    | CaretBar
    | CaretBlock

(* What the renderer needs of the choices: the text column, the caret's shape and the indent
   level's width (the indent guides). *)
typedef EditorLook = @{
    columns = TextColumns,
    caret = CaretShape,
    indent = IndentSpaces
}

typedef RunPrefs = @{
    autosave_on = OptValue,
    autosave_s = OptValue,
    workers = OptValue,
    search_threads = OptValue,
    parallel_wrap = OptValue,
    tab_cache = OptValue,
    closed_max = OptValue,
    closed_mb = OptValue,
    tree_row = OptValue,
    tree_indent = OptValue,
    tip_ms = OptValue,
    merge_scale = OptValue,
    merge_context = OptValue,
    indent = IndentSpaces,
    page_lines = OptValue,
    wheel_px = OptValue,
    wheel_rows = OptValue,
    double_click_ms = OptValue,
    trace_frames = OptValue,
    trace_metrics = OptValue,
    jitter = OptValue,
    counters = OptValue,
    wrap_columns = TextColumns,
    cursor_shape = OptValue,
    peek_lines = PeekLines,
    peek_columns = PeekColumns
}

#define OPT_COUNT 26
macdef THREAD_SETTING_MAX = 32

fun run_prefs_default():<> RunPrefs
(* The i-th choice, 0 <= i < OPT_COUNT (the order of config.json). *)
fun opt_at(i: natLt(OPT_COUNT)):<> Opt
fun opt_get(run: RunPrefs, o: Opt):<> OptValue
(* v brought into the range of o. *)
fun opt_set(run: RunPrefs, o: Opt, v: Int):<!wrt> RunPrefs
fun opt_on(run: RunPrefs, o: Opt):<> bool
(* The name in config.json, quoted; and the name a rejected value is logged under. *)
fun opt_key(o: Opt):<> string
fun opt_kind(o: Opt):<> string
fun opt_default(o: Opt):<> OptValue
fun opt_min(o: Opt):<> OptValue
fun opt_max(o: Opt):<> OptValue

(* How a choice is shown: a switch (0 or 1), a number, or the caret's shape by name. *)
datatype OptShow =
    | ShowSwitch
    | ShowNumber
    | ShowCaret

(* How a "+" or "-" press steps a choice: by its step, or (the autosave pause) by a step that
   grows with the value. *)
datatype OptStepping =
    | SteppingFixed
    | SteppingGrowing

(* The most a choice can be set to in the window: its own maximum, or the machine's cores. *)
datatype OptLimit =
    | LimitMax
    | LimitCores

(* Everything one choice is, in one record (options.hats opt_spec): its name in config.json
   (quoted) and the name a rejected value is logged under, the window's label and unit, its
   range, the step of a press, how it is shown and how far it can go. The default lives in
   run_prefs_default. *)
typedef OptSpec = @{
    key = string,
    kind = string,
    label = string,
    unit = string,
    lo = OptValue,
    hi = OptValue,
    step = OptValue,
    stepping = OptStepping,
    show = OptShow,
    limit = OptLimit
}

fun opt_spec(o: Opt):<> OptSpec
(* The renderer's share of the choices; editor_look_default is that of run_prefs_default. *)
fun editor_look(run: RunPrefs):<> EditorLook
fun editor_look_default():<> EditorLook

(* What one key did to a line editor (ui_menu.sats edit_line). EditCopied and EditCut put the
   selected text on the clipboard buffer (the shell then owns the selection; a cut also changed
   the text); EditPaste asks the shell for the clipboard (edit_line_paste inserts it). *)
datatype EditResult =
      EditNone
    | EditChanged
    | EditSubmit
    | EditCancel
    | EditCopied
    | EditCut
    | EditPaste

(* The selection of a line editor: caret is where typing goes, mark the other end of the
   selection (mark = caret: nothing selected). Byte offsets into the text, on UTF-8 character
   starts. The text is a Buf whose length the type does not carry, so an offset beyond the text
   (the text changed under it) reads as its end (ui_menu.sats edit_line_caret / edit_line_mark). *)
typedef LineSelection = @{
    caret = Nat,
    mark = Nat
}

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
    | DragSearchScroll
    | DragSettingsScroll

fun is_side_none(x: Sidebar):<> bool
fun is_side_files(x: Sidebar):<> bool
fun is_side_search(x: Sidebar):<> bool
fun is_menu_none(x: MenuKind):<> bool
fun is_prompt_none(x: PromptKind):<> bool
fun is_prompt_newfile(x: PromptKind):<> bool
fun is_prompt_newfolder(x: PromptKind):<> bool
fun is_prompt_rename(x: PromptKind):<> bool
fun is_view_edit(x: ViewMode):<> bool
fun is_view_read(x: ViewMode):<> bool
fun is_edit_none(x: EditResult):<> bool
(* The text changed: typed, deleted or cut (a paste changes it when it arrives). *)
fun is_edit_changed(x: EditResult):<> bool
fun is_edit_submit(x: EditResult):<> bool
fun is_edit_cancel(x: EditResult):<> bool
(* The clipboard buffer was filled from the selection (copy or cut). *)
fun is_edit_clip_filled(x: EditResult):<> bool
fun is_edit_paste(x: EditResult):<> bool
fun is_drag_none(x: DragKind):<1> bool
fun is_drag_tab(x: DragKind):<1> bool
fun is_drag_file(x: DragKind):<1> bool
fun is_drag_split(x: DragKind):<1> bool
fun is_drag_doc_scroll(x: DragKind):<1> bool
fun is_drag_tree_scroll(x: DragKind):<1> bool
fun is_drag_search_scroll(x: DragKind):<1> bool
fun is_drag_settings_scroll(x: DragKind):<1> bool
fun is_drag_editor_font_slider(x: DragKind):<1> bool
fun is_drag_doc_font_slider(x: DragKind):<1> bool
(* 0 = edit, 1 = read: the session file code. *)
fun view_mode_code(v: ViewMode):<> [c:nat | c <= 1] int(c)
(* The sort menu row and the preferences file code, 0..5 in the order of the datatype. *)
fun tree_sort_code(s: TreeSort):<> [c:nat | c <= 5] int(c)
(* A code outside 0..5 is the first order. *)
fun tree_sort_of_code{n:int}(n: int(n)):<> TreeSort

(* At least UI_TOPBAR_HEIGHT / UI_PANE_HEADER_HEIGHT; line_h is the font's line height (font_line_h), a
   screen coordinate, so the bars are too. *)
typedef ChromeTopH = [h:int | h >= 40; h <= PX_MAX + 14] int(h)
typedef ChromeHdrH = [h:int | h >= 32; h <= PX_MAX + 8] int(h)

fun chrome_topbar_h(line_h: PxNat):<> ChromeTopH
fun chrome_hdr_h(line_h: PxNat):<> ChromeHdrH

(* A window narrower than this is laid out as on a phone (application/private/ui/narrow.hats); what is touched there is
   at least so tall, and the drawer at most so wide. *)
macdef UI_NARROW_BELOW = 600

stadef UI_TOUCH_SIZE = 48

macdef UI_TOUCH_SIZE = 48
macdef UI_DRAWER_WIDTH = 320
macdef UI_SIDEBAR_WIDTH = 280
macdef UI_SIDEBAR_MIN_WIDTH = 160
macdef UI_SIDEBAR_GRAB_WIDTH = 12
macdef UI_TOPBAR_HEIGHT = 40
macdef UI_PANE_HEADER_HEIGHT = 32
macdef UI_DOC_TOP_Y = 72
macdef UI_TAB_FIXED_WIDTH = 200
(* The narrowest a tab gets before the tab strip scrolls: twice 44, the width below which the
   close button used to lose its full 24 pixels. Ten such tabs fill the strip of a 1280 pixel
   window beside the default sidebar (1280 - 280 - a 96 pixel mode button - 16 = 888). *)
macdef UI_TAB_MIN_WIDTH = 88
(* The scroll arrows at the two ends of a strip that overflows. *)
macdef UI_TAB_ARROW_WIDTH = 20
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
macdef UI_FONT_PX_MIN = 12
macdef UI_FONT_PX_MAX = 80
macdef UI_NAVIGATION_FLASH_NS = 1000000000LL
