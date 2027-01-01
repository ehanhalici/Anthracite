(* A place or an extent in the window: a place inside a widget (UiIn) and a few pixels more. *)
stadef PLACE_MAX = UI_IN_MAX + PX_MAX
typedef Place = [v:int | ~PLACE_MAX <= v; v <= PLACE_MAX] int(v)

(* The comparisons below are taken in 64 bits: a sum or difference of two places may pass the int
   range. *)

(* p lies before the edge at a + w. *)
fun before_edge(p: Place, a: Place, w: Place): bool =
    llint_of_int(p) < llint_of_int(a) + llint_of_int(w)

(* a + b < c, a + b <= c, a - b >= c. *)
fun sum_below(a: Place, b: Place, c: Place): bool =
    llint_of_int(a) + llint_of_int(b) < llint_of_int(c)

fun sum_at_most(a: Place, b: Place, c: Place): bool =
    llint_of_int(a) + llint_of_int(b) <= llint_of_int(c)

fun gap_at_least(a: Place, b: Place, c: Place): bool =
    llint_of_int(a) - llint_of_int(b) >= llint_of_int(c)

(* The byte position a lies c bytes after b. *)
fun gap_is(a: Nat, b: Nat, c: Nat): bool = a - b = c

(* The steps of a cycle over n tabs: x + 1 when there is such a tab, else the first; x - 1 when it is
   not negative, else the last. *)
fun cycle_next{n:nat | n <= TABS_MAX}(x: TabIx, n: int(n)): [r:nat] int(r) =
    if x < n - 1 then x + 1 else 0

fun cycle_prev{n:pos | n <= TABS_MAX}(x: TabIx, n: int(n)): [r:nat] int(r) =
    if x > 0 then x - 1 else n - 1

(* (x, y) lies in the w by h rectangle at (rx, ry); its right and bottom edges are outside. *)
fun in_rect(x: Place, y: Place, rx: Place, ry: Place, w: Place, h: Place): bool =
    x >= rx andalso before_edge(x, rx, w) andalso y >= ry andalso before_edge(y, ry, h)

(* A pointer position while something is dragged: the search panel is the tallest it reaches. *)
typedef DragPos = [v:int | ~SEARCH_PX_MAX <= v; v <= SEARCH_PX_MAX] int(v)

(* How far apart two screen positions are. *)
fun px_apart(a: DragPos, b: DragPos): [d:nat] int(d) =
    if a < b then arith_sub(b, a) else arith_sub(a, b)

typedef SearchDocumentStamp = @{
    document = ptr,
    (* ~1 for no document *)
    generation = intGte(~1)
}

(* The settings window's categories, in the order of its left column. *)
datatype SettingsTab =
    | SetGeneral
    | SetAppearance
    | SetEditor
    | SetSaving
    | SetPerformance
    | SetAdvanced
    | SetShortcuts

(* Where a chunk of the merge lies in the window's body: its top and its height. *)
typedef ChunkPlace = @{
    top = WindowH,
    height = WindowH
}

(* The places of the n chunks of a merge; merge_dialog.hats lays them out. *)
datavtype MergePlaces =
    | {n:nat | n <= MERGE_CHUNKS}{l:addr} MergePlaces of (arrayptr(ChunkPlace, l, n), int(n))

fun merge_places_make{n:nat | n <= MERGE_CHUNKS}(n: int(n)): MergePlaces =
    MergePlaces(mem_array_make_elt<ChunkPlace>(i2sz(n), @{top = 0, height = 0}), n)

fun merge_places_free(places: MergePlaces): void = let
    val+ ~MergePlaces(rows, n) = places
in
    mem_array_free<ChunkPlace>(rows, i2sz(n))
end

(* The merge window: the note's path, the merge, its scroll, each chunk's place, the width
   they were laid out for (~1 to lay out again) and the height of them all, cut at WINDOW_Y_MAX
   (2^30 pixels: the scroll goes no further). *)
datavtype MergeSlot =
    | MergeClosed of ()
    | MergeShown of (Buf, Merge, WindowH, MergePlaces, intGte(~1), WindowH)

fun merge_slot_open(slot: !MergeSlot): bool =
    case+ slot of
    | MergeClosed() => false
    | MergeShown(_, _, _, _, _, _) => true

fun merge_slot_free(slot: MergeSlot): void =
    case+ slot of
    | ~MergeClosed() => ()
    | ~MergeShown(path, m, _, rows, _, _) => let
            val () = buf_free(path)
            val () = merge_free(m)
        in
            merge_places_free(rows)
        end

datatype DownZone =
      DownMenu
    (* only in a narrow window: all of it while the name lies open, the cards of the open notes and the bar at the bottom *)
    | DownName
    | DownTabList
    | DownBottom
    | DownResize
    | DownTopbar
    | DownSidebar
    | DownEditor

(* Where a press landed, read when it is taken (open_general_context.hats, down_hit): the zone
   (DownMenu whenever a menu is open). *)
typedef DownHit = @{
    x = Px,
    y = Px,
    sidew = PxNat,
    button = Btn,
    mods = Mods,
    zone = DownZone
}

(* What a press asks of the platform, carried out by app_event after the press: own_selection,
   this program now owns CLIPBOARD and PRIMARY (a context menu's Cut, Copy or Copy image filled
   the clip buffer, which answers other clients); request_paste, ask for the CLIPBOARD text (the
   menu's Paste or Paste as plain text), which arrives as EvPaste and goes to app_paste. *)
typedef MouseEffects = @{
    own_selection = Toggle,
    request_paste = Toggle
}

fun mouse_effects_none(): MouseEffects = @{own_selection = Off, request_paste = Off}

(* The note preview of the link under the pointer in reading mode (link_peek.hats). Idle: none
   (the pointer is off the notes, or a press or a key closed it). Waiting: the pointer rests in
   a note; at due_ns the link under it is looked for. Shown: a link's note is shown and the
   pointer is on the link or on the box. Closing: the pointer left both; at due_ns the box
   closes unless the pointer came back to one of them first. *)
datatype PeekState =
      PeekIdle
    | PeekWaiting
    | PeekShown
    | PeekClosing

(* A press held in the preview's box (link_peek_events.hats). Free: none. Down: a left press
   that has not moved off its offset; its release follows the link there. Dragged: the press
   selects (it moved, it extends with shift, or it selected a word); its release follows none. *)
datatype PeekGrip =
      PeekGripFree
    | PeekGripDown
    | PeekGripDragged

(* The point where the pointer rests (at_x, at_y, from the motion that started the wait) and
   where it was last (last_x, last_y); for a shown preview the tab `tab` the link was found in, its node and its span on that row (left,
   right, top, as tabs_link_spot gave them), the band of rows around the point the link may be
   in (row_lo, row_hi: a line height either way), the box drawn last (0 wide before one is), a
   press held in it (grip) and the offset and double-click time of the last press there. *)
typedef LinkPeek = @{
    state = PeekState,
    due_ns = Deadline,
    tab = TabIx,
    node = Nat,
    at_x = Px,
    at_y = Px,
    last_x = Px,
    last_y = Px,
    left = CaretX,
    right = CaretX,
    top = WindowY,
    row_lo = PxSum,
    row_hi = PxSum,
    box = PeekFrame,
    grip = PeekGrip,
    click_at = Nat,
    click_ns = Instant
}

fun link_peek_none(): LinkPeek =
    @{
        state = PeekIdle,
        due_ns = 0LL,
        tab = 0,
        node = 0,
        at_x = 0,
        at_y = 0,
        last_x = 0,
        last_y = 0,
        left = 0,
        right = 0,
        top = 0,
        row_lo = 0,
        row_hi = 0,
        box = @{drawn = PeekNothing, x = 0, y = 0, w = 0, h = 0},
        grip = PeekGripFree,
        click_at = 0,
        click_ns = 0LL
    }

(* The files a vault search goes through (ixf, ixp): as they were listed, all of them or a listing
   that was cut, or to be listed again since the vault changed. *)
datatype SearchCatalog =
    | CatalogStale
    | CatalogWhole
    | CatalogCut

(* What the finger that pulls moves: a slider or the edge of the sidebar as the mouse does, an end of the selection, or
   what lies under it. *)
datatype TouchAim =
    | AimNone
    | AimMouse
    | AimEnd
    | AimNote
    | AimTree
    | AimResults
    | AimStrip
    | AimSettings
    | AimMerge
    | AimMenu
    | AimList

(* The finger: whether one was the last to point, what it moves, where it was, and what of a row it has moved on. An end of
   the selection is held off_x, off_y from the finger. *)
typedef TouchHeld = @{
    seen = Toggle,
    aim = TouchAim,
    x = Px,
    y = Px,
    part = WindowY,
    off_x = Px,
    off_y = Px
}

fun touch_held_none(): TouchHeld =
    @{seen = Off, aim = AimNone, x = 0, y = 0, part = 0, off_x = 0, off_y = 0}

(* What the wide layout has, kept while the window is narrow (narrow.hats). *)
typedef WideKept = @{
    side = Sidebar,
    sidew = PxPos,
    split = Toggle
}

(* A name of the tree in a narrow window takes so many lines at most, each so tall at most (tree_rows.hats). *)
#define TREE_LINES_MAX 32
#define TREE_LINE_MOST 1000
typedef TreeLines = [n:pos | n <= TREE_LINES_MAX] int(n)

(* What those lines were counted for, and how tall one is. *)
typedef TreeFit = @{
    w = PxNat,
    indent = OptValue,
    line = natLte(TREE_LINE_MOST)
}

(* A row's height: each line after the first adds its own. *)
stadef TREE_TALL_MAX = OPT_VALUE_MAX + TREE_LINES_MAX * TREE_LINE_MOST
typedef TreeTall = [h:int | 26 <= h; h <= TREE_TALL_MAX] int(h)

(* How much of visible row view is above the top of the tree in a narrow window: it holds while that row is the first
   shown (treescroll), so whatever scrolls by rows begins at the top of one. *)
typedef TreePast = @{
    view = TreeRows,
    px = natLte(TREE_TALL_MAX)
}

vtypedef App_record = @{
    vault = Buf,
    tabs = Tabs,
    cache = Cache,
    closed = ClosedDocs,
    (* the shown tab of the left (or only) pane and of the right one *)
    active = TabIx,
    righti = TabIx,
    split = Toggle,
    focus = Toggle,
    side = Sidebar,
    fontpx = FontPx,
    doc_fontpx = FontPx,
    clip = Buf,
    menu = MenuKind,
    menux = Px,
    menuy = PxSum,
    drag = DragKind,
    (* the tab or tree row being dragged, ~1 when none is *)
    dragi = TabIx,
    prompt = PromptKind,
    promptb = Buf,
    query = Buf,
    qfocus = Toggle,
    tree = Buf,
    tmeta = Buf,
    topen = Buf,
    tn = TreeRows,
    treescroll = TreeRows,
    (* the rows no closed folder hides, a word each, and how many: ~1 until they are looked for again (tree_seen_ready).
       What changes the rows or opens a folder says so there *)
    tree_seen = Buf,
    tree_seen_n = [n:int | ~1 <= n; n <= TREE_ROWS_MAX] int(n),
    tree_past = TreePast,
    (* a byte for each row, the lines of its name: 0 until it comes near the page. The visible row to bring into sight
       once the heights around it are known, ~1 for none *)
    tree_lines = Buf,
    tree_fit = TreeFit,
    tree_show = [r:int | ~1 <= r; r <= TREE_ROWS_MAX] int(r),
    hits = Buf,
    hmeta = Buf,
    hn = natLte(200),
    ixf = IxFiles,
    ixp = Buf,
    ixq = Buf,
    hjump = Buf,
    (* where the opened result leads (jump_line ~1 when no jump waits) *)
    jump_line = TabIx,
    jump_col = Nat,
    scope = SearchScope,
    (* the first result row shown *)
    hscroll = Sz,
    (* so much of it is above the top of the results in a narrow window, while it is the first (search_past_px) *)
    search_past = @{row = Sz, px = SearchPx},
    search_state = SearchState,
    search_pattern = Option_vt(LiteralPattern),
    (* the next catalog record to search; the tab searched in the document scope *)
    search_cursor = Sz,
    search_document = TabIx,
    search_source = SearchDocumentStamp,
    search_skipped = bool,
    search_catalog = SearchCatalog,
    search_layout = SearchGeometry,
    sel = TreeSource,
    (* what a listing that was cut left out, until one tells the whole: the path of the selected
       row (sel is then ~1; empty for none), and the open directories, one path a line *)
    sel_unseen = Buf,
    dirs_unseen = Buf,
    treedirty = Toggle,
    paste = Toggle,
    (* the node a press landed on, ~1 when none *)
    hiti = TabIx,
    downx = Px,
    downy = PxSum,
    scratch = Buf,
    imgpath = Buf,
    viewmode = ViewMode,
    vault_select = Toggle,
    vpaths = Buf,
    vnames = Buf,
    vmeta = Buf,
    vcnt = VaultCnt,
    hoverx = Px,
    (* the pointer row: a motion writes a Px, a self-test a tree row below the document top *)
    hovery = PxSum,
    sidew = PxPos,
    btnw = PxNat,
    modew = PxSumNat,
    menuw = PxSumNat,
    tb_h = ChromeTopH,
    hdr_h = ChromeHdrH,
    editor_focused = Toggle,
    cursor_pane = PaneIx,
    (* what the last press in the editor found drawn under its point (tabs_point_on) *)
    press_on = PointOn,
    click_ctrl = Toggle,
    (* the release opens what the last press was on (press_opens) *)
    click_opens = Toggle,
    tree_flash_row = TreeSource,
    tree_flash_until_ns = Deadline,
    tab_pane = Buf,
    (* the tab strips' scroll: the left (or only) pane's and the right pane's *)
    strip_l = TabStripMemo,
    strip_r = TabStripMemo,
    open_dirs = Buf,
    selected_search_row = TabIx,
    flash_until_ns = Deadline,
    (* The time of the event or frame being handled (ingress_now when it began): flash
     deadlines, double clicks and the frame's drawing read it instead of the clock. *)
    now = Instant,
    fsm = EditorState,
    tab_hists = TabHistList,
    keymap = Keymap,
    chord_active = Toggle,
    chord_mods = KmMods,
    chord_key = KmKey,
    doc_h_left = DocY,
    doc_h_right = DocY,
    doc_vh = PxPos,
    doc_top_y = WindowH,
    scroll_drag_pane = PaneIx,
    scroll_drag_grab_y = WindowY,
    pan_start_y = Px,
    pan_start_scroll = DocY,
    tree_drag_pending = Toggle,
    (* the window size of the last frame or event; a self-test sets a page height (a sum) *)
    last_w = PxPos,
    last_h = PxSumPos,
    last_click_ns = Instant,
    last_click_x = DragPos,
    last_click_y = DragPos,
    last_click_pos = TabIx,
    last_click_tab = TabIx,
    settings_open = Toggle,
    settings_tab = SettingsTab,
    settings_scroll = WindowH,
    (* the editor font size when its slider's drag began (settings_font_px) *)
    settings_drag_px = FontPx,
    menu_var = MenuVariant,
    menu_sub = SubmenuL1,
    menu_sub_x = Px,
    menu_sub_y = PxSum,
    menu_sub_w = PxSumNat,
    menu_tree_idx = TreeSource,
    paste_plain = Toggle,
    (* the selection of the line editor that takes the keys (prompt, vault path or search
       query; one at a time), and whether a paste for it waits for the clipboard *)
    line_sel = LineSelection,
    line_paste = Toggle,
    (* what a keyboard outside the program was shown (text_field.hats), and whether it comes up *)
    field = TextField,
    field_up = Toggle,
    touch = TouchHeld,
    (* the window is as narrow as a phone's: one note at a time, and the sidebar covers it *)
    narrow = Toggle,
    wide = WideKept,
    (* the tallest that window was at this width: a keyboard makes it lower *)
    tall_w = PxPos,
    tall_h = PxSumPos,
    (* whether the cards of the open notes lie over the page, and how far they are scrolled *)
    list_open = Toggle,
    (* what the cards show of their notes, by tab; none while they are shut *)
    card_pages = [n:nat] CardPages(n),
    (* whether the note's whole name lies below the bar that cuts it *)
    name_open = Toggle,
    list_at = natLte(PX_MAX),
    (* the sheet a menu is there: how far its rows are scrolled, and where the note was before the sheet moved it, ~1 while
       none did (sheet.hats) *)
    sheet_at = natLte(PX_MAX),
    sheet_tab = TabIx,
    sheet_from = DocPlace,
    (* one category of the settings has the window there, not the list of them *)
    settings_page = Toggle,
    tree_sort = TreeSort,
    (* the settings window's choices (config.json) *)
    run = RunPrefs,
    (* whether the next frame must ask the renderer's answers again: set by a change in
       the vault (ensure_index_step.hats, frame_answers) *)
    answers_stale = bool,
    (* the cut name under the pointer (name_tip.hats) *)
    tip_key = intGte(~1),
    tip_deadline_ns = Deadline,
    (* when the choices and the session are written (save_app_session); 0 when they are as saved *)
    session_due = Deadline,
    (* the note preview of the link under the pointer (link_peek.hats): its state, the note it
       holds, and the link's target as written (kept for the frames it is looked for again) *)
    peek = LinkPeek,
    peek_note = PeekNote,
    peek_rel = Buf,
    peek_anchor = Buf,
    (* other programs' changes, and the merge they ask for *)
    watch = Watcher,
    (* the unsaved copies, which this program alone writes *)
    copies = Watcher,
    merge = MergeSlot,
    (* where the last press landed: app_press reads it once, its rest (app_press_rest) goes on
       from it with the renderer *)
    press_hit = DownHit,
    (* what one unit of the frame's background work cost in the passes timed so far: sizes the
       next pass's quota (work_rate.sats) *)
    work_rate = WorkRate,
    notice = Buf (* one line shown until the next key or click: a refused note (note_open.hats) *)
}

datavtype App_ =
    APP of App_record

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absviewtype). Kanit disi cast veya ham C yoktur. *)
assume App = App_

extern fun search_job_clear(s: &App_record >> _): void

fun merge_is_open(s: &App_record): bool = merge_slot_open(s.merge)

(* Which modal window is open: the one source of truth for what the keys, presses, wheel and hover
   go to. The flags stay the stored state (the merge slot, settings_open, vault_select); this is a
   view over them. Should two ever be set together, the merge window wins, then the settings
   window, then the vault picker: the order the key, press and wheel dispatch always took. *)
datatype AppModal =
    | ModalNone
    | ModalMerge
    | ModalSettings
    | ModalVault

fun app_modal(s: &App_record): AppModal =
    if merge_is_open(s) then
        ModalMerge
    else if is_on(s.settings_open) then
        ModalSettings
    else if is_on(s.vault_select) then
        ModalVault
    else
        ModalNone

fun modal_is_none(m: AppModal): bool =
    case+ m of
    | ModalNone() => true
    | ModalMerge() => false
    | ModalSettings() => false
    | ModalVault() => false

(* No modal window is open: the page, the sidebar and the bars are what the pointer is on. *)
fun no_modal_open(s: &App_record): bool = modal_is_none(app_modal(s))

(* First tab of [i, min(len, n)) in the pane, ~1 when none: i < n is proven. *)
fun pane_first_in{n,l:nat | l <= n; l <= SZ_MAX}{i:nat | i <= l} .<l-i>. (
    b: !BufN(n),
    pane: PaneIx,
    i: int(i),
    l: int(l)
): [r:int | ~1 <= r; r < l] int(r) =
    if i >= l then
        ~1
    else if bufn_get(b, i) = pane then
        i
    else
        pane_first_in(b, pane, arith_add(i, 1), l)

fun tab_pane_find_first(b: &Buf >> _, pane: PaneIx): TabIx = let
    val () = buf_index_var(b)
    val l = bufn_len(b)
    val r = pane_first_in(b, pane, 0, l)
    val () = buf_unindex_var(b)
in
    r
end

fun tab_pane_has(b: &Buf >> _, pane: PaneIx): bool = tab_pane_find_first(b, pane) >= 0

(* Pane of tab i: the table holds one byte per tab, so a tab outside [0, len) is in
   pane 0 (explicit, as the guarded reads were). The index is tested against
   bufn_len, a static bound by the capacity, so the read is proven. *)
fun tab_pane_at_in{c:nat}(b: !BufN(c), i: TabIx): PaneIx =
    if i < 0 then
        0
    else if i < bufn_len(b) then
        (if bufn_get(b, i) = 1 then 1 else 0)
    else
        0

fun tab_pane_at(b: &Buf >> _, i: TabIx): PaneIx = let
    val () = buf_index_var(b)
    val v = tab_pane_at_in(b, i)
    val () = buf_unindex_var(b)
in
    v
end

(* Stores the pane of tab i; a tab outside [0, len) has no entry. *)
fun tab_pane_put_in{c:nat}(b: !BufN(c), i: TabIx, v: PaneIx): void =
    if i < 0 then
        ()
    else if i < bufn_len(b) then
        bufn_set(b, i, v)
    else
        ()

fun tab_pane_put(b: &Buf >> _, i: TabIx, v: PaneIx): void = let
    val () = buf_index_var(b)
    val () = tab_pane_put_in(b, i, v)
in
    buf_unindex_var(b)
end

(* left = pane entries still to append (n - length). *)
fun tab_pane_grow{k:nat} .<k>. (left: int(k), tab_pane: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = buf_push(tab_pane, 0)
    in
        tab_pane_grow(left - 1, tab_pane)
    end

fun sync_tab_pane(tab_pane: &Buf >> _, n: Nat): void = let
    val l = buf_len(tab_pane)
in
    if l < n then
        tab_pane_grow(n - l, tab_pane)
    else if l > n then
        buf_truncate(tab_pane, n)
    else
        ()
end

(* The first k bytes of the indexed pane table are set: k <= length <= capacity
   are static facts, so every write is proven in range. *)
fun tab_pane_fill_run{m:nat}{k,i:nat | i + k <= m; i + k <= SZ_MAX} .<k>. (
    b: !BufN(m),
    k: int(k),
    v: PaneIx,
    i: int(i)
): void =
    if k = 0 then
        ()
    else let
        val () = bufn_set(b, i, v)
    in
        tab_pane_fill_run(b, k - 1, v, i + 1)
    end

fun tab_pane_fill_in{m:nat}(b: !BufN(m), n: Nat, v: PaneIx): void = let
    val len = bufn_len(b)
in
    if n < len then
        tab_pane_fill_run(b, n, v, 0)
    else
        tab_pane_fill_run(b, len, v, 0)
end

fun tab_pane_fill_all(b: &Buf >> _, n: Nat, v: PaneIx): void = let
    val () = buf_index_var(b)
    val () = tab_pane_fill_in(b, n, v)
    val () = buf_unindex_var(b)
in
end

fun tab_pane_init_split(b: &Buf >> _, n: Nat, right_i: TabIx): void = let
    val () = sync_tab_pane(b, n)
    val () = tab_pane_fill_all(b, n, 0)
    val () = tab_pane_put(b, right_i, 1)
in
end

fun save_session_impl(
    pf: !Ingress | vault: !Buf,
    font_px: FontPx,
    doc_font_px: FontPx,
    viewmode: ViewMode,
    split: Toggle,
    active: TabIx,
    righti: TabIx,
    side_open: Toggle,
    sidew: PxNat,
    tab_pane: !Buf,
    open_dirs: !Buf,
    ts: !Tabs
): void =
    if buf_len(vault) > 0 then
        config_save_session(
            pf | buffer_c_string(vault),
            @{
                font_px = font_px,
                doc_font_px = doc_font_px,
                viewmode = viewmode,
                split = split,
                active = active,
                righti = righti,
                side_open = side_open,
                sidew = sidew
            },
            tab_pane,
            open_dirs,
            ts
        )
    else
        ()

(* Row i = k - rem of the k rows; rem counts the rows left. *)
fun collect_open_dirs_m{k,rem:nat | rem <= k} .<rem>. (
    tree: !Buf,
    meta: &Buf >> _,
    topen: !Buf,
    open_dirs: &Buf >> Buf,
    k: int(k),
    rem: int(rem)
): void =
    if rem > 0 then let
        val i = arith_sub(k, rem)
        val is_dir = is_dir_mark(meta_dir(meta, i), DirYes)
        val is_open = buf_byte_is(topen, i, 1)
        val () =
            if is_dir andalso is_open then (
                case+ tree_meta_row(meta, i) of
                | ~Some_vt(row) => (
                        case+ buffer_append_sized(open_dirs, tree, row.text_off, row.text_len) of
                        | RangeCopied() => buf_push(open_dirs, CHAR_LF)
                        | RangeOutside() => stored_range_told("open_dir")
                    )
                | ~None_vt() => ()
            ) else
                ()
    in
        collect_open_dirs_m(tree, meta, topen, open_dirs, k, rem - 1)
    end else
        buffer_preserve(open_dirs)

fun collect_open_dirs(
    tree: !Buf,
    meta: &Buf >> _,
    topen: !Buf,
    n: TreeRows,
    open_dirs: &Buf >> Buf
): void = let
    val () = buffer_clear(open_dirs)
in
    collect_open_dirs_m(tree, meta, topen, open_dirs, n, n)
end

(* The open directories: those of the rows, then those a cut listing left out. *)
fun sync_open_dirs_from_tree(s: &App_record >> _): void =
    if s.tn > 0 then let
        val () = collect_open_dirs(s.tree, s.tmeta, s.topen, s.tn, s.open_dirs)
    in
        buffer_append_all(s.open_dirs, s.dirs_unseen)
    end else
        ()

(* No row is listed: nothing of the rows that were reaches the open directories any more. *)
fun tree_rows_clear(s: &App_record >> _): void = let
    val () = buffer_clear(s.tree)
    val () = buffer_clear(s.tmeta)
    val () = buffer_clear(s.topen)
    val () = s.tree_seen_n := ~1
    val () = buffer_clear(s.tree_lines)
    val () = s.tree_show := ~1
in
    s.tn := 0
end

(* A row selected (~1 for none): a selection the listing left out is given up. *)
fun tree_select(s: &App_record >> _, row: TreeSource): void = let
    val () = s.sel := row
in
    buffer_clear(s.sel_unseen)
end

(* What is remembered of the layout is the wide one's. *)
fun side_kept(s: &App_record): Sidebar = if is_on(s.narrow) then s.wide.side else s.side

fun sidew_kept(s: &App_record): PxPos = if is_on(s.narrow) then s.wide.sidew else s.sidew

fun split_kept(s: &App_record): Toggle = if is_on(s.narrow) then s.wide.split else s.split

fun save_app_prefs(pf: !Ingress | s: &App_record): void =
    config_save_prefs(pf | s.fontpx, s.doc_fontpx, sidew_kept(s), s.tree_sort, s.run)

(* How long a changed session waits: the changes made meanwhile go in the same write. *)
macdef SESSION_WAIT_NS = 1500000000LL

(* The session is to be written, SESSION_WAIT_NS after the first change that is not. *)
fun session_mark(pf: !Ingress | s: &App_record >> _): void =
    if s.session_due > 0LL then
        ()
    else
        s.session_due := ingress_now(pf | ) + SESSION_WAIT_NS

(* The choices (config.json) and the session as they are now, written now. *)
fun session_flush(pf: !Ingress | s: &App_record >> _): void = let
    val () = s.session_due := 0LL
    val () = save_app_prefs(pf | s)
    val n = tabs_len(s.tabs)
in
    if n > 0 then let
        val () = sync_open_dirs_from_tree(s)
        val () = sync_tab_pane(s.tab_pane, n)
        val side_open = (if is_side_none(side_kept(s)) then Off else On): Toggle
        val sidew = sidew_kept(s)
        val split = split_kept(s)
    in
        save_session_impl(
            pf | s.vault,
            s.fontpx,
            s.doc_fontpx,
            s.viewmode,
            split,
            s.active,
            s.righti,
            side_open,
            sidew,
            s.tab_pane,
            s.open_dirs,
            s.tabs
        )
    end else
        ()
end

(* The session as it is now is to be saved: written by the frame that finds it due (app_draw), by a
   vault switch and on leaving. *)
fun save_app_session(pf: !Ingress | s: &App_record >> _): void = let
    val n = tabs_len(s.tabs)
    val () =
        if n > 0 then let
            val () = sync_open_dirs_from_tree(s)
        in
            sync_tab_pane(s.tab_pane, n)
        end else
            ()
in
    session_mark(pf | s)
end

fun session_write_due(pf: !Ingress | s: &App_record >> _): void =
    if s.session_due > 0LL andalso s.now >= s.session_due then
        session_flush(pf | s)
    else
        ()

fun make_empty_tabs(): Tabs = let
    var title = buf_make(MAKE_EMPTY_TABS_TITLE_INITIAL_BYTES)
    val () = buffer_append_string(title, "Isimsiz")
    var path = buf_make(MAKE_EMPTY_TABS_PATH_INITIAL_BYTES)
    val doc: Doc = doc_open()
in
    app_tabs_put(tabs_add(TNil(), doc, path, title))
end

fun tabs_fallback(ts: Tabs): Tabs =
    case+ ts of
    | ~TNil() => make_empty_tabs()
    | ~TCons(d, p, t, s, rest) => TCons(d, p, t, s, rest)

(* A session ready for the application: its tabs opened (at least one), the font sizes, the
   view mode, the split, the sidebar, the active and right tab. *)
vtypedef Restored = @(Tabs, FontPx, FontPx, ViewMode, bool, bool, SideW, TabIx, TabIx)

fun open_tab_with(ts: Tabs, d: Doc, path: Buf, sc: DocY): Tabs = let
    var title = buf_make(MAKE_EMPTY_TABS_TITLE_INITIAL_BYTES)
    val () = base_name_no_md(path, title)
    val owned = buffer_clone(path)
    val () = buf_free(path)
in
    app_tabs_put(tabs_append(ts, d, owned, title, sc))
end

(* A saved tab whose file is still there: an image holds no text (as tabs_open opens it),
   a note comes through the door. A note the door refuses opens no tab (logged, the file
   is left as it is); its pane entry is not kept either. *)
fun restore_existing(
    pf: !Ingress | ts: Tabs,
    path: Buf,
    line: TabLine,
    sc: DocY,
    pane: PaneIx,
    tab_pane: &Buf >> Buf
): Tabs =
    if app_is_image(pf | path) then let
        val () = buf_push(tab_pane, pane)
    in
        open_tab_with(ts, doc_open(), path, sc)
    end else
        case+ ingress_read_note(pf | buffer_c_string(path)) of
        | ~NoteRead(note) => let
                var d: Doc = doc_open()
                val () = doc_load_note(d, buffer_c_string(path), note)
                val () = doc_loaded_log(buffer_c_string(path))
                val () = doc_work_publish(d)
                val () =
                    if line > 0 then
                        doc_request_place(d, line)
                    else
                        ()
                val () = buf_push(tab_pane, pane)
            in
                open_tab_with(ts, d, path, sc)
            end
        | ~NoteMissing() => let
                val () = buf_push(tab_pane, pane)
            in
                open_tab_with(ts, doc_open(), path, sc)
            end
        | ~NoteRejected(e) => let
                val () = ingress_reject("note", e, "session_tab_skipped")
                val () = buf_free(path)
            in
                ts
            end

(* The saved tabs in order; a tab whose file is gone is not restored. Without a split
   every tab is in the left pane. *)
fun restore_tabs{n:nat} .<n>. (
    pf: !Ingress | xs: SessionTabs(n),
    ts: Tabs,
    split: Toggle,
    tab_pane: &Buf >> Buf
): Tabs =
    case+ xs of
    | ~STabsNil() => ts
    | ~STabsCons(path, line, sc, pane, rest) => let
            val ts2 = (
                if ingress_exists(pf | buffer_c_string(path)) then
                    restore_existing(
                        pf | ts,
                        path,
                        line,
                        sc,
                        (
                            case+ split of
                            | On() => tab_pane_code(pane)
                            | Off() => 0
                        ): PaneIx,
                        tab_pane
                    )
                else let
                    val () = buf_free(path)
                in
                    ts
                end
            ): Tabs
        in
            restore_tabs(pf | rest, ts2, split, tab_pane)
        end

(* A saved index of the opened tabs: one past the last opened tab (tabs whose file is
   gone) is the last tab; n is at least 1 (tabs_fallback). *)
fun opened_tab_index(n: Nat, o: Option_vt([i:nat] int(i))): TabIx =
    case+ o of
    | ~None_vt() => 0
    | ~Some_vt(i) => if i < n then i else n - 1

fun restore_session(
    pf: !Ingress | s: Session,
    tab_pane: &Buf >> Buf,
    open_dirs: &Buf >> Buf
): Restored =
    case+ s of
    | ~SessionOf(px, dpx, vm, sp, so, sw, act, ri, saved, od) => let
            val () = buffer_clear(tab_pane)
            val old_dirs = open_dirs
            val () = open_dirs := od
            val () = buf_free(old_dirs)
            val tabs = tabs_fallback(restore_tabs(pf | saved, TNil(), toggle_of(sp), tab_pane))
            val () =
                if buf_len(tab_pane) = 0 then
                    buf_push(tab_pane, 0)
                else
                    ()
            val n = tabs_len(tabs)
            val split = sp andalso tab_pane_has(tab_pane, 1)
        in
            @(tabs, px, dpx, vm, split, so, sw, opened_tab_index(n, act), opened_tab_index(n, ri))
        end

(* The session of a vault with config.json over it. Without config.json yet, it is written
   once from the session. *)
fun load_vault_tabs(
    pf: !Ingress | target: string,
    tab_pane: &Buf >> Buf,
    open_dirs: &Buf >> Buf
): Restored = let
    var s = config_load_session(pf | target)
    val prefs = config_load_prefs(pf | s)
    val @(tabs, px, dpx, vm, sp, so, sw, act, ri) = restore_session(pf | s, tab_pane, open_dirs)
    val () = (
        case+ prefs of
        | ~PrefsLoaded() => ()
        | ~PrefsLacking(_) => config_save_prefs(pf | px, dpx, sw, SortNameAsc, run_prefs_default())
    )
in
    @(tabs, px, dpx, vm, sp, so, sw, act, ri)
end

(* Before a vault is chosen (the vault picker): one empty tab and config.json. *)
fun no_vault_tabs(pf: !Ingress | tab_pane: &Buf >> Buf, open_dirs: &Buf >> Buf): Restored = let
    var s = session_none()
    val () = (
        case+ config_load_prefs(pf | s) of
        | ~PrefsLoaded() => ()
        | ~PrefsLacking(_) => () (* session_none's defaults stay *)
    )
in
    restore_session(pf | s, tab_pane, open_dirs)
end

(* Below the top bar and the pane header: a sum of two bars. *)
fun doc_top_y_of(s: &App_record): [y:int | y >= 72; y <= 2 * PX_MAX + 22] int(y) =
    arith_add(s.tb_h, s.hdr_h)

(* The rows of a sidebar list or the pixels of the document a wheel notch moves: up (negative) or
   down. *)
typedef WheelStep = [d:int | 0 - OPT_VALUE_MAX <= d; d <= OPT_VALUE_MAX] int(d)

(* The page's top: a narrow window has no pane header, its bar names the note. *)
fun page_top_y_of(s: &App_record): [y:int | y >= 40; y <= 2 * PX_MAX + 22] int(y) =
    if is_on(s.narrow) then
        s.tb_h
    else
        doc_top_y_of(s)

(* How far the open sidebar reaches from the left, over the page or beside it. *)
fun side_reach(s: &App_record): PxNat = if is_side_none(s.side) then 0 else s.sidew

(* The width the sidebar takes from the page: its width when it is open, none when it is closed. A drawer lies over
   the page. *)
fun side_open_w(s: &App_record): PxNat = if is_on(s.narrow) then 0 else side_reach(s)

(* The rows of the menus: a finger has been here, or is likely to. *)
fun menu_rows_of(s: &App_record): MenuRows =
    if is_on(s.narrow) orelse is_on(s.touch.seen) then
        RowsForFinger()
    else
        RowsForMouse()

(* The width of the left pane (of the only one when the editor is not split) in the width d right
   of the sidebar: between none and all of d, which is negative in a window narrower than the
   sidebar. *)
fun pane_half{d:int | ~PX_SUM_MAX <= d; d <= PX_SUM_MAX}(
    split: Toggle,
    d: int(d)
): [q:int | (d >= 0 && 0 <= q && q <= d) || (d < 0 && d <= q && q <= 0)] int(q) =
    if is_on(split) then px_half(d) else d

(* The divider between split panes: halfway across the window right of the sidebar. *)
fun pane_mid{s:nat | s <= PX_MAX}{w:pos | w <= PX_MAX}(sidew: int(s), w: int(w)): PxNat =
    arith_add(sidew, px_half(arith_sub(w, sidew)))

(* A pane's document body below its top oy, in a window h tall: at least one pixel. *)
fun pane_body_h{h:pos}{y:nat}(h: int(h), oy: int(y)): [p:pos | p <= h] int(p) =
    if oy < h then arith_sub(h, oy) else 1

(* The open menu's width: the measured one, or the default before the first measure. *)
fun menu_width_shown(s: &App_record): PxSumNat = if s.menuw > 0 then s.menuw else UI_MENU_WIDTH

fun tree_top_y_of(s: &App_record): [y:int | y >= 48; y <= 2 * PX_MAX + 30] int(y) =
    arith_add(page_top_y_of(s), 8)

fun tree_row_h(s: &App_record): [h:int | 26 <= h; h <= OPT_VALUE_MAX] int(h) =
    if is_on(s.narrow) then
        max(UI_TOUCH_SIZE, max(s.run.tree_row, arith_add(s.fontpx, 14)))
    else
        max(s.run.tree_row, arith_add(s.fontpx, 14))

(* The store of closed tabs holds no more than the settings allow. *)
fun trim_closed(s: &App_record >> _): void = let
    val count: int = s.run.closed_max
    (* The setting stops at 256 MB (options.hats); a value past 2047 MB, which no setting holds,
       is taken as 2047 MB, the most an int counts in bytes. *)
    val mb = s.run.closed_mb
    val bytes: int =
        if mb <= 2047 then
            mb * 1048576
        else
            2047 * 1048576
in
    pending_work_publish(closed_docs_trim(s.closed, count, bytes))
end

fun topbar_tabs_x0(s: &App_record): [x:int | 124 <= x; x <= PX_MAX] int(x) =
    if not(is_side_none(s.side)) then
        max(124, s.sidew)
    else
        124

(* A prompt or the vault path field takes the keys (else the search query, when it has the focus). *)
fun line_prompt_has_keys(s: &App_record): bool =
    is_on(s.vault_select) orelse not(is_prompt_none(s.prompt))

(* The line editor that takes the keys now starts with its caret at the end of its text, nothing
   selected: called where the focus may have moved to another field or a field's text was
   replaced (a prompt opens or closes, the search panel opens, a press). *)
fun line_selection_reset(s: &App_record >> _): void =
    if line_prompt_has_keys(s) then
        s.line_sel := line_selection_end(s.promptb)
    else
        s.line_sel := line_selection_end(s.query)
