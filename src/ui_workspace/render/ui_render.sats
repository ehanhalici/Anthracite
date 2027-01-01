staload "mem.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "flag.sats"
staload "ui_workspace/visual/visual_plan.sats"
staload "ui_workspace/visual/visual_query.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "ui_workspace/common/ui_common.sats"
staload "gfx/gfx.sats"
staload "data_image/img_common.sats"
staload "data_image/image.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_ast/document/doc.sats"
staload "effect/need.sats"
staload "foundation/work_tally.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_strip.sats"
staload "ui_workspace/embed/embedded_doc.sats"
staload "data_ast/document/doc_geometry.sats"
staload "data_ast/layout/visual_rows.sats"

(* The link a point inside an embed falls on: the embedded document (its identity and parse
   generation), the node, the document's source stamp; for a link found where it is drawn also
   its span on the point's row (left, right) and that row's top (0 for an embed node). node = ~1:
   no link. *)
typedef EmbedLinkHit = @{
    child = ptr,
    version = Nat,
    node = NodeRef,
    source = EmbedSourceStamp,
    left = CaretX,
    right = CaretX,
    top = WindowY
}

typedef EmbeddedSelection = @{
    parent = ptr,
    parentVersion = Nat,
    node = Nat,
    child = ptr,
    childVersion = Nat,
    anchor = DocPos,
    caret = DocPos,
    start = DocPos,
    finish = DocPos,
    dragged = bool,
    source = EmbedSourceStamp,
    view = VisualKey,
    link = EmbedLinkHit
}

datatype EmbedNavigationKind =
      EmbedNavigationNone
    | EmbedNavigationFile
    | EmbedNavigationExternal
    (* A cut search found nothing: path is then the link as it is written, nothing to open. *)
    | EmbedNavigationUntold

datavtype EmbedViewState =
      EmbedViewPending
    | EmbedViewReady of (VisualKey, DocGeometry)

datatype EmbedWorkBand =
      EmbedWorkVisible
    | EmbedWorkOverscan

typedef EmbedWorkScope = @{
    active = bool,
    document = ptr,
    anchorLine = AnchorLine,
    scroll = DocYD,
    height = WindowH,
    foreground = bool,
    childDelta = WindowY,
    band = EmbedWorkBand
}

(* One draw pass's share of background work, in the units the work counts: grants of
   work_allow (loading an embed and laying it out take one each) and off-screen lines a
   deferred document may shape when no worker thread shapes them. The shell sizes it from
   the time it measured for earlier passes (application work_rate); the core reads no clock. *)
stadef WORK_QUOTA_MAX = 4096
typedef WorkUnits = [q:nat | q <= WORK_QUOTA_MAX] int(q)

typedef WorkQuota = @{
    embeds = WorkUnits,
    lines = WorkUnits
}

datatype ImageFitTo =
      ImageFitToColumn
    | ImageFitToBox

(* How the images of a document are sized: to their column (every document; doc, most and
   tallest are not read), or, for the one document doc (its identity: the note a link preview
   holds), also to at most most high, keeping their aspect; tallest: the highest of its images
   at their column laid out this pass (one above most was made lower). A flat record: setting
   it each frame allocates nothing. *)
typedef ImageFit = @{
    to = ImageFitTo,
    doc = ptr,
    most = PxPos,
    tallest = PxNat
}

(* now: the time of the frame being drawn; quota: what the draw pass may still do (work left
   over sets pending, and the shell draws the next frame at once); fit: how images are sized
   (the column, unless the pass names a box; each pass begins at the column). *)
typedef EmbedWorkState = @{
    enabled = bool,
    quota = WorkQuota,
    pending = bool,
    scope = EmbedWorkScope,
    now = Instant,
    fit = ImageFit
}

datavtype EmbedPins(int) =
    | EmbedPinsNil(0)
    | {n:nat} EmbedPinsCons(n + 1) of (Buf, EmbedSourceStamp, VisualKey, EmbedPins(n))

vtypedef EmbedPinsAll = [n:nat] EmbedPins(n)

(* ---- The frame's answer memo ----------------------------------------------------
   The renderer reads nothing. What it needs from outside is a request kept in the cache's
   memo (Need(k) of effect/need.sats, in the shape of a key); the shell answers the requests
   (Answer(k), kept in the entry's slot) before the frame (an entry used by the last frame is
   asked again, so it is as fresh as a read at the start of the frame) and between draw
   passes (a request the frame made unanswered is answered and the frame is drawn again).
   Until it is answered a request reads as the absent thing (no stamp, no media), and the
   frame that made it is not left on the screen. *)
(* The index says whether the kind looks for a media file in one of the folders searched for it
   (in this order). *)
datatype MemoKindOf(media:bool) =
    | MemoStamp(false)
    | MemoNote(false)
    | MemoFile(false)
    | MemoHead(false)
    | MemoStat(false)
    | MemoResolve(false)
    | MemoInAttachments(true)
    | MemoInAssets(true)
    | MemoInImages(true)

typedef MemoKind = [m:bool] MemoKindOf(m)
typedef MediaFolder = MemoKindOf(true)

(* kind, the path (the vault of a resolve or a media), the link (empty when the kind has none). *)
datavtype MemoKey =
    MemoKey of (MemoKind, Buf, Buf)

(* Whether the search behind a resolved path saw every directory. A cut one is logged when its answer
   replaces one that was not: a link asked again every frame does not log every frame. *)
datatype PathSearch =
    | PathSearchWhole
    | PathSearchCut

datavtype MemoSlot =
    | SlotAsked of ()
    (* A stamp; for a stat and an image sniff the exists field is the answer. *)
    | SlotFlat of (SourceStamp)
    (* A resolved path (none: a cut search found nothing), a media file (none: there is none). *)
    | SlotPath of (Option_vt(Buf), PathSearch)
    | SlotNote of (NoteRead)
    | SlotFile of (FileRead)

(* The used flag: the entry was looked up since the shell last refreshed the memo. The memo
   holds at most MEMO_MAX entries: past it a request is not made (it reads as absent), and the
   shell reports the full memo. *)
#define MEMO_MAX 65536

datavtype MemoList(n:int) =
    | MemoNil(0) of ()
    | {n:nat | n < MEMO_MAX} MemoCons(n + 1) of (MemoKey, MemoSlot, bool, MemoList(n))

vtypedef Memo = [n:nat] MemoList(n)

fun memo_free{n:nat}(m: MemoList(n)):<1> void
fun memo_bounded{n:nat}(m: !MemoList(n)):<> [n <= MEMO_MAX] void
fun memo_count{n:nat}(m: !MemoList(n)):<> [n <= MEMO_MAX] int(n)
fun memo_key_free(key: MemoKey):<1> void
fun memo_slot_free(slot: MemoSlot):<1> void

(* A side of a loaded image in pixels: 0 of a failed load, ~1 while its file is not read yet. *)
typedef ImagePx = [v:int | ~1 <= v; v <= IMAGE_SIDE_MAX] int(v)

(* The render cache: one list per kind of entry, each indexed by its length (every walker
   terminates on n) and walked by the operations of its own kind only. The order inside a list
   is its order of use (the newest entry first); the kinds have no order among them. *)
(* An image as it was loaded: the stamp its file had then, its texture and sides (~1: nothing is
   loaded yet), and the frame it was looked up in last (cache_frame_now). *)
typedef HeldTexture = @{
    stamp = EmbedSourceStamp,
    tex = Tex,
    w = ImagePx,
    h = ImagePx,
    seen = Instant
}

datavtype TextList(n:int) =
    | TextNil(0) of ()
    | {n:nat} TextCons(n + 1) of (Buf, HeldTexture, TextList(n))

datavtype EmbedList(n:int) =
    | EmbedNil(0) of ()
    | {n:nat} EmbedCons(n + 1) of (Buf, EmbedSourceStamp, Doc, PxNat, PxSumNat, EmbedList(n))

datavtype SelectList(n:int) =
    | SelectNil(0) of ()
    | {n:nat} SelectCons(n + 1) of (EmbeddedSelection, Buf, SelectList(n))

(* The embed views: at most VIEWS_MAX of them (user-approved, 2026-12-17). A full list takes no
   new view: a pending one is not marked (the embed is still loaded and drawn) and a ready one is
   not kept (its geometry goes back to its document). The shell reports the full list. *)
#define VIEWS_MAX 65536

datavtype ViewList(n:int) =
    | ViewNil(0) of ()
    | {n:nat | n < VIEWS_MAX} ViewCons(n + 1) of (
          Buf,
          EmbedSourceStamp,
          EmbedViewState,
          ViewList(n)
      )

datavtype WorkList(n:int) =
    | WorkNil(0) of ()
    | {n:nat} WorkCons(n + 1) of (EmbedWorkState, EmbedPinsAll, WorkList(n))

(* What a draw found wrong, kept in the cache until the shell logs it after the frame
   (app_draw): the texts are the ones the draw logged itself before. An image load is reported
   with the path it was loaded from (logged as img_load logged it before). *)
datavtype RenderReport =
    | ReportImageLoad of (ImageOutcome, Buf)
    | ReportImageNoTexture of ()
    | ReportImageSizeOver of (Nat, WindowH)
    | ReportViewNodeCount of ()
    | ReportViewerFailed of (Buf)

datavtype RenderReportList(int) =
    | ReportsNil(0) of ()
    | {n:nat} ReportsCons(n + 1) of (RenderReport, RenderReportList(n))

vtypedef RenderReports = [n:nat] RenderReportList(n)

vtypedef Cache = @{
    texts = [n:nat] TextList(n),
    embeds = [n:nat] EmbedList(n),
    selections = [n:nat] SelectList(n),
    views = [n:nat | n <= VIEWS_MAX] ViewList(n),
    work = [n:nat] WorkList(n),
    memo = Memo,
    (* the newest first *)
    reports = RenderReports,
    (* of the embedded documents loaded or let go *)
    doc_work = PendingWork
}

fun cache_empty():<> Cache
(* Frees every entry and leaves the cache as cache_empty makes it, in place. *)
fun cache_reset(c: &Cache >> _):<1> void
(* The reports of the draws since the last take, in the order they were made; the cache keeps
   none. *)
fun cache_reports_take(c: &Cache >> _):<!wrt> RenderReports
(* The work of the embedded documents loaded or let go since the last take. *)
fun cache_doc_work_take(c: &Cache >> _):<!wrt> PendingWork
fun render_reports_free{n:nat}(xs: RenderReportList(n)):<1> void

(* A draw pass begins: now is its frame's time (read by the shell through ingress), quota its
   share of the background work (one step of the frame's embed and shaping work). *)
fun cache_work_begin(cache: &Cache >> _, now: Instant, quota: WorkQuota):<1> void
(* What the pass begun last has left of its quota (nothing before any pass). *)
fun cache_work_left(cache: !Cache):<> WorkQuota
(* The share of a pass before anything was measured: 8 grants and 64 lines. *)
fun cache_work_quota_default():<> WorkQuota
(* The time of the frame begun last (0 before any frame). *)
fun cache_frame_now(cache: !Cache):<> Instant
fun cache_work_pending(cache: !Cache):<> bool
(* The frame has more to do than it did (answers still to come): a frame follows at once. *)
fun cache_work_mark_pending(cache: !Cache):<!wrt> void
(* The shell takes the memo out of the cache to answer it, and puts it back. *)
fun cache_memo_take(cache: &Cache >> _):<!wrt> Memo
fun cache_memo_put(cache: &Cache >> _, m: Memo):<1> void
(* Some request of the memo has no answer yet. *)
fun cache_memo_unanswered(cache: &Cache >> _):<> bool
(* Limited Unicode math preview, not a full TeX/MathJax layout engine. Appends. *)
fun math_append_preview{nD1,tD1:nat}{s,f:int}(
    d: !DocOf(nD1, tD1),
    start: int(s),
    finish: int(f),
    destination: &Buf >> _
):<1> void

fun cache_clear_embed_selection(cache: &Cache >> _):<1> void
fun cache_copy_embed_selection(cache: &Cache >> _, destination: &Buf >> _):<1> bool
fun cache_embed_selection_active(cache: !Cache):<> bool
fun cache_embed_selection_dragged(cache: !Cache):<> bool
fun cache_embed_navigation(
    cache: &Cache >> _,
    vault: !Buf,
    path: &Buf >> _,
    anchor: &Buf >> _
):<1> EmbedNavigationKind

typedef EmbedCacheStats = @{
    documents = Nat,
    views = [v:nat | v <= VIEWS_MAX] int(v),
    pending = [v:nat | v <= VIEWS_MAX] int(v),
    viewBytes = llint
}

fun cache_embed_stats(cache: !Cache):<1> EmbedCacheStats
(* The number of embed views the cache holds, pending ones included. *)
fun cache_embed_view_count(cache: !Cache):<> [n:nat | n <= VIEWS_MAX] int(n)
fun tabs_embed_select(
    f: !Font,
    r: !Rend,
    tabs: !Tabs,
    index: TabIx,
    x: CaretX,
    y: PointY,
    ox: PxSumNat,
    width: Px,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    extend: Toggle
):<1> bool

(* The work not taken yet and that of the documents it held. *)
fun cache_free(c: Cache):<1> PendingWork
(* The renderer has none of its textures any more (gfx/present.sats): the images are read again as the frames ask. *)
fun cache_textures_gone(c: &Cache >> _):<1> void
fun draw_doc{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    ph: PxNat,
    scroll: DocY,
    lh: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode
):<1> void
(* The tabs of one pane's strip in view, from its run (tab_strip_run): active is the shown tab,
   filter the pane (~1: every tab), hx, hy the pointer. Tabs left of the view are skipped, the walk
   ends at the view's right edge. *)
fun draw_tabrow_run(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    run: TabRun,
    active: TabIx,
    filter: PaneFilter,
    tab_pane: !Buf,
    hx: Px,
    hy: PxSum
):<1> Tabs
(* The tab under x and whether x is on its close button; both are left as they are when no tab
   is there (x outside the view or past the last tab). *)
fun tab_hit_run(
    ts: !Tabs,
    run: TabRun,
    x: Px,
    filter: PaneFilter,
    tab_pane: !Buf,
    out_ti: &intGte(~1) >> _,
    out_close: &bool >> _
):<1> void
(* The tab index under x, or the one value below zero when no tab is there. *)
fun tab_find_at_run(
    ts: !Tabs,
    run: TabRun,
    x: Px,
    filter: PaneFilter,
    tab_pane: !Buf
):<1> [r:int | r >= ~1] int(r)
(* The tab under x, its left edge and whether its title is wider than the room beside the close
   button; left as they are when no tab is there. *)
fun tab_hover_run(
    f: !Font,
    r: !Rend,
    ts: !Tabs,
    run: TabRun,
    x: Px,
    filter: PaneFilter,
    tab_pane: !Buf,
    out_ti: &intGte(~1) >> _,
    out_bx: &PxSum >> _,
    out_over: &bool >> _
):<1> void
fun draw_focus(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    idx: TabIx,
    ox: PxSumNat,
    oy: WindowY,
    pw: PxNat,
    ph: PxPos,
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode
):<1> Tabs
fun draw_focus_pane(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    idx: TabIx,
    ox: PxSumNat,
    oy: WindowY,
    pw: PxNat,
    ph: PxPos,
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode,
    shover: Toggle,
    sdrag: Toggle,
    hovy: PxSum,
    look: EditorLook,
    out_h: &DocY >> _
):<1> Tabs
fun tabs_click_oy(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    idx: TabIx,
    x: CaretX,
    y: PointY,
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    lh: PxSumNat,
    scratch: &Buf >> _,
    keep: Toggle,
    hiti: &NodeRef >> _
):<1> Tabs

(* Where the selection of a tab begins and ends on the screen, for what a finger moves it by: the places left of its first
   character and right of its last one, and how high their rows are. some = false when nothing is selected. *)
typedef SelectionEnd = @{
    x = CaretX,
    y = WindowY,
    row = [h:nat | h <= WINDOW_Y_MAX] int(h),
    at = Nat
}

typedef SelectionEnds = @{
    some = bool,
    first = SelectionEnd,
    last = SelectionEnd
}

fun tabs_selection_ends(
    f: !Font,
    r: !Rend,
    ts: !Tabs,
    idx: TabIx,
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    lh: PxSumNat,
    scratch: &Buf >> _
):<1> SelectionEnds
fun tabs_point_was_raw(
    ts: !Tabs,
    idx: TabIx,
    y: PointY,
    oy: WindowY,
    lh: PxSumNat,
    viewmode: ViewMode
):<1> bool
fun line_quote_prefix{nD1,tD1:nat}{s,e:int}(
    d: !DocOf(nD1, tD1),
    ls: int(s),
    le: int(e)
):<1> [w:nat] int(w)
(* The advance of the fold arrow's glyph, 8 when the face has none: a glyph advance, a screen coordinate. *)
fun font_arrow_w(f: !Font, r: !Rend):<1> PxPos

(* The left edge of a pane's text column: right of the pane's own left edge, a natural. *)
stadef COLUMN_X_MAX = PX_SUM_MAX + PX_SUM_MAX
typedef ColumnX = [x:nat | x <= COLUMN_X_MAX] int(x)

(* How deep embeds nest: level 0 is a tab's page, level l + 1 a note embedded at level l (the
   link preview's note is drawn as level 1). MAX_EMBED_DEPTH of ui_render.dats is this bound as a
   value. *)
stadef EMBED_LEVEL_MAX = 8

(* The left edge of the text column of a document at embed level l, and of an embed's box in it.
   Each level moves right by the embed's indent and by the inset from its bar to its text, each at
   most PX_MAX; only the preview's box, a window coordinate, may start left of 0. *)
stadef TEXT_X_MAX(l:int) = COLUMN_X_MAX + 2 * PX_MAX * l
typedef TextXAt(l:int) = [x:int | ~PX_MAX <= x; x <= TEXT_X_MAX(l)] int(x)
typedef BoxXAt(l:int) = [x:int | ~PX_MAX <= x; x <= TEXT_X_MAX(l) + PX_MAX] int(x)
typedef TextX = TextXAt(EMBED_LEVEL_MAX)
typedef BoxX = BoxXAt(EMBED_LEVEL_MAX)

(* Left of a text column by a few metrics of the font (the fold arrow, the line numbers). *)
typedef GutterX = [x:int | ~3 * PX_SUM_MAX <= x; x <= TEXT_X_MAX(EMBED_LEVEL_MAX)] int(x)

fun arrow_pos_x(f: !Font, r: !Rend, colx: TextX):<1> GutterX
fun gutter_num_end_x(f: !Font, r: !Rend, colx: TextX):<1> GutterX

(* How a tab's page is shown: the view and the characters of its column. *)
typedef PageLook = @{
    view = ViewMode,
    columns = TextColumns
}

(* The left edge of a text column of look.columns characters in the pane at ox, pw wide. *)
fun editor_colx(f: !Font, r: !Rend, ox: PxSumNat, pw: Px, look: PageLook):<1> ColumnX
(* An embed's box (its left bar) starts this far right of the column of document d: the width of
   the spaces before it on its line, cut at PX_MAX (farther right than any window reaches). *)
fun embed_box_indent{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix)
):<1> PxNat
(* The box of a quote or callout starts this far right of the text column: one step for each quote
   or callout around node i, cut at PX_MAX (farther right than any window reaches). *)
fun container_indent{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    step: PxNat
):<1> PxNat
fun embed_text_x{x:int | x <= TEXT_X_MAX(EMBED_LEVEL_MAX) + PX_MAX}(
    f: !Font,
    box_x: int(x)
):<1> [t:int | x <= t; t <= x + PX_MAX] int(t)
(* The width the text of an embed is laid out at, for a box this wide. *)
fun embed_text_width{p:int | p <= PX_MAX}(f: !Font, r: !Rend, parent: int(p)):<1> PxPos
(* The width the text of embed node i of d is laid out at, in drawing and in clicks alike, when
   its parent's text column starts at colx in the pane at ox, pw wide. *)
fun embed_box_text_width{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    ox: PxSumNat,
    pw: Px,
    colx: TextX
):<1> PxPos
(* The width of a text column of look.columns zero advances, narrowed to the pane at ox, pw wide. *)
fun editor_colw(f: !Font, r: !Rend, ox: PxSumNat, pw: Px, look: PageLook):<1> PxPos

(* The text column of tab idx in the pane at ox, pw wide, as its document was last laid out
   (the column of look before that, and when it was laid out in the other view): x its left edge,
   w its width. *)
typedef TextColumnAt(l:int) = @{
    x = TextXAt(l),
    w = PxNat
}

typedef TextColumn = TextColumnAt(0)

fun tab_text_column(
    f: !Font,
    r: !Rend,
    ts: !Tabs,
    idx: TabIx,
    ox: PxSumNat,
    pw: Px,
    look: PageLook
):<1> TextColumn

(* ---- The reading view -----------------------------------------------------------------
   One renderer draws a document as it is read: a tab's page, the note a link preview shows and
   the note an embed shows. They differ only in where: the clip the document shows in (x, y, w,
   h), how far it is scrolled up (its y scroll is drawn at the clip's top), its text column and
   its line height; its embed level; and in whose selection is drawn. The layout under it is the
   page's too
   (prepare_document_layout at the column's width and the document's line height). *)

(* Whose selection the view draws: the document's own caret and anchor (a tab, the preview's
   box), or none (an embed's selection belongs to the page). *)
datatype ReadSelection =
    | ReadSelectionOwn
    | ReadSelectionNone

typedef ReadViewAt(l:int) = @{
    level = int(l),
    x = BoxX,
    y = WindowY,
    w = Px,
    h = WindowH,
    scroll = DocYD,
    column = TextColumnAt(l),
    lh = PxSumNat
}

typedef ReadView = [l:nat | l <= EMBED_LEVEL_MAX] ReadViewAt(l)

fun take_path{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), dst: &Buf >> _):<1> void
fun take_anchor{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), dst: &Buf >> _):<1> void
fun with_md(path: !Buf, dst: &Buf >> _):<1> void
(* The laid-out document height in pixels. *)
fun prepare_document_layout{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    colw: PxNat,
    viewmode: ViewMode
):<1> DocPx
(* The node covering y, scanning from the first node: None when no node covers it. *)
fun node_covering{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    y: PointY,
    oy: WindowY,
    scroll: DocYD
):<1> Option_vt(NodeIx(nD1))
fun draw_nodes{nD1,tD1:nat}{i:int}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    ph: PxSumNat,
    scroll: DocYD,
    lh: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    i: int(i),
    viewmode: ViewMode,
    cols: TextColumns
):<1> void
fun draw_image_viewer(
    f: !Font,
    r: !Rend,
    path: !Buf,
    ox: PxSumNat,
    oy: WindowY,
    pw: PxNat,
    ph: PxPos,
    c: &Cache >> _,
    scratch: &Buf >> _
):<1> void

(* ---- The note a link names, under the pointer (application link_peek.hats) ----
   tabs_link_spot: the link of tab idx's document under (x, y), the document drawn at ox, oy in
   a pane pw wide; it reads the rows only (no caret moves). The link is found where it is drawn
   (render link_hit.hats), in the page or inside an embed shown in it (its embeds too).
   LinkSpotNote is a wiki or markdown link to a note (an outside address, an embed and a link
   to its own note are not): its node, its span on the point's row (left, right) and that
   row's top; rel and anchor are its target as written. *)
datatype LinkSpotKind =
      LinkSpotNone
    | LinkSpotNote

typedef LinkSpot = @{
    kind = LinkSpotKind,
    node = Nat,
    left = CaretX,
    right = CaretX,
    top = WindowY
}

(* No link under the point. *)
fun link_spot_none():<> LinkSpot

datatype PeekDrawn =
      PeekNothing
    | PeekBox

typedef PeekFrame = @{
    drawn = PeekDrawn,
    x = Px,
    y = Px,
    w = PxNat,
    h = PxSumNat
}

(* Whether the layout the box showed last was made with every answer it asked the shell for.
   Asking: an image or an embedded note it shows was a request not answered yet (or the note has
   not been drawn yet), so its heights may still move: the line the anchor names is kept at the
   box's top. Answered: nothing was left asked; the wheel moves the text from there. *)
datatype PeekLaidState =
      PeekAsking
    | PeekAnswered

(* The held note as the box showed it last: laid out by the reading view at the width, the
   document line height and the box's highest inner height (its images' cap) it was laid out at;
   its height (to the bottom of its last line of text), how far its text is scrolled up in the
   box, the most it may be (its height less the box's inner height) and the highest of its
   images at their column (one above the box's height was fitted to the box: the layout is the
   box's own, link_peek_release). *)
typedef PeekLaid = @{
    laid = PeekLaidState,
    width = PxNat,
    lh = PxSumNat,
    most = PxNat,
    height = DocPx,
    limit = DocPx,
    scroll = DocPx,
    tallest = PxNat
}

(* How wide the box of an image is: column, the box width of the text column, and most, the
   box's highest inner height, that the fit was made for (it starts again when either changes),
   and box, the box width the image is shown at (column, or narrower while the image at that
   width is higher than most). *)
typedef PeekFit = @{
    column = PxNat,
    most = PxNat,
    box = PxNat
}

(* The note a shown preview holds while it is open. None: not looked for yet, or the request
   for it is not answered. Missing: the link names no note. Held: the note (its document, its
   resolved path and its source's stamp), taken from the embed cache and given back when the
   preview closes (link_peek_release), laid out for the box and drawn from there. Image: the
   link names an image file; the preview's own one-line note embedding it (its document, the
   image's path), laid out and drawn as the note's embeds are, freed when the preview closes. *)
datavtype PeekNote =
    | PeekNoteNone of ()
    | PeekNoteMissing of ()
    | PeekNoteHeld of (Doc, Buf, EmbedSourceStamp, PeekLaid)
    | PeekNoteImage of (Doc, Buf, PeekLaid, PeekFit)

(* Where the box goes: below (x, below), or above `above` when the window (w, h) ends first;
   lh is the line height of the note's text. *)
typedef PeekPlace = @{
    x = Px,
    below = PxSum,
    above = PxSum,
    w = PxPos,
    h = PxPos,
    lh = PxNat
}

(* The box's size from the choices: its text column (peek_columns) and rows (peek_lines). *)
typedef PeekLook = @{
    columns = PeekColumns,
    lines = PeekLines
}

datatype PeekWay =
      PeekWayUp
    | PeekWayDown

fun tabs_link_spot(
    f: !Font,
    r: !Rend,
    ts: !Tabs,
    idx: TabIx,
    x: CaretX,
    y: PointY,
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    rel: &Buf >> _,
    anchor: &Buf >> _
):<1> LinkSpot

(* What a press finds drawn under its point (render point_hit.hats): a link, the frame of an embed,
   an image, a task's box, or none of these (text, the blank space beside any of them, and
   the source of an image or an embed).
   node is the node's index and at its start in the source (~1 and 0 for PointNothing). *)
datatype PointKind =
      PointNothing
    | PointLink
    | PointEmbed
    | PointImage
    | PointTask

typedef PointOn = @{
    what = PointKind,
    node = NodeRef,
    at = DocPos
}

fun point_on_none():<> PointOn
fun point_is_image(on: PointOn):<> bool

(* What is drawn under (x, y) in tab idx's document, drawn at ox, oy in a pane pw wide; no caret
   moves. *)
fun tabs_point_on(
    f: !Font,
    r: !Rend,
    ts: !Tabs,
    idx: TabIx,
    x: CaretX,
    y: PointY,
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    lh: PxSumNat,
    viewmode: ViewMode,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
):<1> PointOn

(* The box of the note the link (rel, anchor, as written) names: a note not looked for yet is
   resolved and read through the frame's memo first. It is laid out and drawn by the reading
   view (as a tab's page is) in a column of look.columns zero advances (peek_columns, narrowed
   to the window), at the document's line height; the box is as high as the text, at most
   look.lines rows and the window's room, its text scrolled up as the note's PeekLaid says. An
   image the link names is shown at the column's width, narrower when it would be higher than
   the box may be. PeekNothing while the note is a request not answered. *)
fun draw_link_peek(
    f: !Font,
    r: !Rend,
    rel: !Buf,
    anchor: !Buf,
    note: &PeekNote >> _,
    at: PeekPlace,
    look: PeekLook,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
):<1> PeekFrame

(* The preview closed: a held note goes back to the embed cache. *)
fun link_peek_release(c: &Cache >> _, note: PeekNote):<1> void
(* The program ends: a held note is freed. *)
fun link_peek_note_free(note: PeekNote):<1> PendingWork
(* A wheel notch over the box: the held note's text moves step pixels, inside its range. *)
fun link_peek_scroll(note: &PeekNote >> _, way: PeekWay, step: PxNat):<!wrt> void

(* ---- The beginning of a note on its card (application note_cards.hats) ----
   CardPageHeld: a small document of its own with that text, the text it was made of, and the layout it was drawn with last.
   The open note itself keeps the layout of its pane. *)
typedef CardLaid = @{
    laid = PeekLaidState,
    width = PxNat,
    lh = PxSumNat
}

datavtype CardPage =
    | CardPageNone of ()
    | CardPageHeld of (Doc, Buf, CardLaid)

(* The lines of a card's name as they are drawn, each with its place from the top. *)
#define CARD_NAME_LINES 12

datavtype CardLines(int) =
    | CardLinesNil(0) of ()
    | {n:nat} CardLinesCons(n + 1) of (natLt(CARD_NAME_LINES), FontSpanLayout, CardLines(n))

(* CardNameHeld: the name, the width and the size of the text its lines were made for, and how many they are. *)
datavtype CardName =
    | CardNameNone of ()
    | {n:nat} CardNameHeld of (Buf, PxPos, FontPx, natLte(CARD_NAME_LINES), CardLines(n))

datavtype CardPages(int) =
    | CardPagesNil(0) of ()
    | {n:nat} CardPagesCons(n + 1) of (CardName, CardPage, CardPages(n))

fun card_name_free(name: CardName):<1> void

(* text as it is read, from the top, in the w by h pixels at (x, y), at the font's size; what is further down is cut. *)
fun draw_card_page(
    f: !Font,
    r: !Rend,
    text: !Buf,
    md: Toggle,
    page: &CardPage >> _,
    x: PxNat,
    y: WindowY,
    w: PxPos,
    h: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
):<1> void
fun card_pages_free{n:nat}(pages: CardPages(n)):<1> PendingWork

(* How far the held note's text is scrolled up (0 when none is held). *)
fun link_peek_scrolled(note: !PeekNote):<> DocPx
(* The width the held note's rows were laid out at (0 when none is held). *)
fun link_peek_laid_width(note: !PeekNote):<!ntm> Nat

(* The box is a read-only view of the held note with a caret and a selection of its own (the
   note's document's, emptied when the note is taken and given back). A press puts the caret at
   the point (At), a drag or a shift press extends the selection to it (Extend), a double
   press selects the word there (Word). The point is in the box drawn last (box), the font at
   the document's size. An image link's box has no text to select. *)
datatype PeekSelect =
      PeekSelectAt
    | PeekSelectExtend
    | PeekSelectWord

(* The caret or selection moved as how says; the offset under (x, y) (0 when nothing is held). *)
fun link_peek_select(
    f: !Font,
    note: !PeekNote,
    box: PeekFrame,
    x: CaretX,
    y: PointY,
    how: PeekSelect,
    scratch: &Buf >> _
):<1> Nat
(* Something is selected in the box. *)
fun link_peek_selected(note: !PeekNote):<1> bool
(* dst becomes the selected bytes of the held note (as the editor copies); false, dst
   untouched, when nothing is selected. *)
fun link_peek_copy(note: !PeekNote, dst: &Buf >> _):<1> bool
(* Where the link drawn under (x, y) in the box goes (found as a reading-mode click finds a
   link, resolved through the frame's memo against the held note's path): path and anchor as
   cache_embed_navigation gives them; None off every link, or while the resolution is a
   request not answered. *)
fun link_peek_link(
    f: !Font,
    note: !PeekNote,
    box: PeekFrame,
    x: CaretX,
    y: PointY,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    path: &Buf >> _,
    anchor: &Buf >> _
):<1> EmbedNavigationKind
