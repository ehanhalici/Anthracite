staload "mem.sats"
staload "foundation/instant.sats"
staload "foundation/int_kinds.sats"
staload "flag.sats"
staload "ui_workspace/common/ui_common.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/embed/embedded_doc.sats"
staload "data_ast/document/doc_geometry.sats"
staload "data_ast/layout/visual_rows.sats"
typedef EmbedLinkHit = @{child=ptr,version=int,node=int,source=EmbedSourceStamp}
typedef EmbeddedSelection = @{parent=ptr,parentVersion=int,node=int,child=ptr,childVersion=int,
  anchor=int,caret=int,start=int,finish=int,dragged=bool,source=EmbedSourceStamp,view=VisualKey,link=EmbedLinkHit}
datatype EmbedNavigationKind = EmbedNavigationNone | EmbedNavigationFile | EmbedNavigationExternal
datavtype EmbedViewState = EmbedViewPending | EmbedViewReady of (VisualKey,DocGeometry)
datatype EmbedWorkBand = EmbedWorkVisible | EmbedWorkOverscan
typedef EmbedWorkScope = @{active=bool,document=ptr,anchorLine=int,scroll=int,height=int,
  foreground=bool,childDelta=int,band=EmbedWorkBand}
(* now: the time of the frame being drawn; clock: the shell's time source for the frame's
   embed and background shaping budgets (cache_work_begin). *)
typedef EmbedWorkState = @{enabled=bool,deadline=lint,pending=bool,scope=EmbedWorkScope,now=Instant,clock=Clock}
datavtype EmbedPins(int) =
  | EmbedPinsNil(0)
  | {n:nat} EmbedPinsCons(n+1) of (Buf,EmbedSourceStamp,VisualKey,EmbedPins(n))
vtypedef EmbedPinsAll = [n:nat] EmbedPins(n)

(* The render cache, indexed by its length: every walker terminates on n. *)
datavtype CacheList(n:int) =
  | CNil(0) of ()
  | {n:nat} CCons(n+1) of (Buf, uint, int, int, CacheList(n))
  | {n:nat} CEmbed(n+1) of (Buf, EmbedSourceStamp, Doc, int, int, CacheList(n))
  | {n:nat} CSelection(n+1) of (EmbeddedSelection,Buf,CacheList(n))
  | {n:nat} CView(n+1) of (Buf,EmbedSourceStamp,EmbedViewState,CacheList(n))
  | {n:nat} CWork(n+1) of (EmbedWorkState,EmbedPinsAll,CacheList(n))
vtypedef Cache = [n:nat] CacheList(n)

(* A frame begins: now is its time, clock the time source of its work budgets, both read by
   the shell through ingress. *)
fun cache_work_begin(cache: &Cache >> _, now: Instant, clock: Clock): void
(* The time of the frame begun last (0 before any frame). *)
fun cache_frame_now(cache: !Cache): Instant
fun cache_work_pending(cache: !Cache): bool
(* Limited Unicode math preview, not a full TeX/MathJax layout engine. Appends. *)
fun math_append_preview{nD1,tD1:nat}(d: !DocOf(nD1, tD1),start: int,finish: int,destination: &Buf >> _): void

fun cache_clear_embed_selection(cache: &Cache >> _): void
fun cache_copy_embed_selection(cache: !Cache,destination: &Buf >> _): bool
fun cache_embed_selection_active(cache: !Cache): bool
fun cache_embed_selection_dragged(cache: !Cache): bool
fun cache_embed_navigation(cache: !Cache,vault: !Buf,path: &Buf >> _,anchor: &Buf >> _): EmbedNavigationKind
typedef EmbedCacheStats = @{documents=int,views=int,pending=int,viewBytes=llint}
fun cache_embed_stats(cache: !Cache): EmbedCacheStats
fun tabs_embed_select(f: !Font,r: !Rend,tabs: !Tabs,index: int,x: int,y: int,ox: int,width: int,
  lh: int,vault: !Buf,cache: &Cache >> _,scratch: &Buf >> _,extend: bool): bool

fun cache_free(c: Cache): void
fun draw_doc{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), ox: int, oy: int, pw: int, ph: int, scroll: int, lh: int, vault: !Buf, c: &Cache >> _, scratch: &Buf >> _, viewmode: ViewMode): void
fun draw_tabrow(f: !Font, r: !Rend, ts: Tabs, x: int, active: int, i: int): Tabs
fun draw_tabrow_pane(f: !Font, r: !Rend, ts: Tabs, x: int, active: int, i: int, filter: int, tab_pane: !Buf): Tabs
fun draw_tabrow_pane_w(f: !Font, r: !Rend, ts: Tabs, x: int, avail_w: int, active: int, i: int, filter: int, tab_pane: !Buf): Tabs
fun draw_tabrow_pane_hover(f: !Font, r: !Rend, ts: Tabs, x: int, avail_w: int, active: int, i: int, filter: int, tab_pane: !Buf, hx: int, hy: int): Tabs
fun tab_box_width_for_bar(avail_w: int, pane_tabs: int): [w:nat] int(w)
fun tab_hit_test(f: !Font, r: !Rend, ts: !Tabs, start_x: int, click_x: int, out_ti: &int >> _, out_close: &bool >> _): void
fun tab_hit_test_pane(f: !Font, r: !Rend, ts: !Tabs, start_x: int, click_x: int, filter: int, tab_pane: !Buf, out_ti: &int >> _, out_close: &bool >> _): void
fun tab_hit_test_pane_w(f: !Font, r: !Rend, ts: !Tabs, start_x: int, avail_w: int, click_x: int, filter: int, tab_pane: !Buf, out_ti: &int >> _, out_close: &bool >> _): void
(* The tab index under hover_x, or the one value below zero when no tab is there. *)
fun tab_find_at_x(f: !Font, r: !Rend, ts: !Tabs, start_x: int, hover_x: int, filter: int, tab_pane: !Buf): [r:int | r >= ~1] int(r)
(* The tab index under hover_x in a bar avail_w wide, or the one value below zero when no tab is there. *)
fun tab_find_at_x_w(f: !Font, r: !Rend, ts: !Tabs, start_x: int, avail_w: int, hover_x: int, filter: int, tab_pane: !Buf): [r:int | r >= ~1] int(r)
fun tab_hover_info(f: !Font, r: !Rend, ts: !Tabs, start_x: int, hover_x: int, filter: int, tab_pane: !Buf, out_ti: &int >> _, out_bx: &int >> _, out_over: &bool >> _): void
fun tab_hover_info_w(f: !Font, r: !Rend, ts: !Tabs, start_x: int, avail_w: int, hover_x: int, filter: int, tab_pane: !Buf, out_ti: &int >> _, out_bx: &int >> _, out_over: &bool >> _): void
fun draw_focus(f: !Font, r: !Rend, ts: Tabs, idx: int, ox: int, oy: int, pw: int, ph: int, lh: int, vault: !Buf, c: &Cache >> _, scratch: &Buf >> _, i: int, viewmode: ViewMode): Tabs
fun draw_focus_pane(f: !Font, r: !Rend, ts: Tabs, idx: int, ox: int, oy: int, pw: int, ph: int, lh: int, vault: !Buf, c: &Cache >> _, scratch: &Buf >> _, i: int, viewmode: ViewMode, shover: Toggle, sdrag: Toggle, hovy: int, out_h: &int >> _): Tabs
fun draw_right(f: !Font, r: !Rend, ts: Tabs, split: Toggle, idx: int, ox: int, oy: int, pw: int, ph: int, lh: int, vault: !Buf, c: &Cache >> _, scratch: &Buf >> _, viewmode: ViewMode): Tabs
fun tabs_click(f: !Font, r: !Rend, ts: Tabs, idx: int, x: int, y: int, ox: int, pw: int, scroll_hint: int, lh: int, scratch: &Buf >> _, keep: Toggle, hitk: &NodeKind >> _, hiti: &int >> _, i: int): Tabs
fun tabs_click_oy(f: !Font, r: !Rend, ts: Tabs, idx: int, x: int, y: int, ox: int, oy: int, pw: int, lh: int, scratch: &Buf >> _, keep: Toggle, hitk: &NodeKind >> _, hiti: &int >> _, i: int): Tabs
fun tabs_point_was_raw(ts: !Tabs, idx: int, y: int, oy: int, lh: int, viewmode: ViewMode): bool
fun caret_xy{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), colx: int, oy: int, scroll: int, lh: int, scratch: &Buf >> _, cx: &int >> _, cy: &int >> _): void
fun line_quote_prefix{nD1,tD1:nat}(d: !DocOf(nD1, tD1), ls: int, le: int): [w:nat] int(w)
fun font_arrow_w(f: !Font, r: !Rend): [w:nat] int(w)
(* Screen x coordinates: ScreenX, signed (a column near the left edge puts them left of the pane). *)
fun arrow_pos_x(f: !Font, r: !Rend, colx: int): ScreenX
fun gutter_num_end_x(f: !Font, r: !Rend, colx: int): ScreenX
fun editor_colx(f: !Font, r: !Rend, ox: int, pw: int): ScreenX
fun editor_colw(f: !Font, r: !Rend, ox: int, pw: int): [w:nat] int(w)
fun take_path{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, dst: &Buf >> _): void
fun take_anchor{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, dst: &Buf >> _): void
fun resolve_path(vault: !Buf, rel: !Buf, dst: &Buf >> _): void
fun with_md(path: !Buf, dst: &Buf >> _): void
(* The laid-out document height in pixels. *)
fun prepare_document_layout{nD1,tD1:nat}(f: !Font,d: !DocOf(nD1, tD1), c: &Cache >> _, r: !Rend, vault: !Buf, lh: int, colw: int, viewmode: ViewMode): [h:nat] int(h)
(* The node covering y, scanning from the first node: None when no node covers it. *)
fun node_covering{nD1,tD1:nat}(d: !DocOf(nD1, tD1), y: int, oy: int, scroll: int): Option_vt(int)
fun draw_nodes{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), ox: int, oy: int, pw: int, ph: int, scroll: int, lh: int, vault: !Buf, c: &Cache >> _, scratch: &Buf >> _, i: int, py: &int >> _, pa: &int >> _, viewmode: ViewMode): void
fun draw_image_viewer(f: !Font, r: !Rend, path: !Buf, ox: int, oy: int, pw: int, ph: int, c: &Cache >> _, scratch: &Buf >> _): void
