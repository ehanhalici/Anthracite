staload "mem.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "search/literal/literal_search.sats"
staload "ui_workspace/common/ui_common.sats"
macdef SEARCH_SCOPE_VAULT = 0
macdef SEARCH_SCOPE_DOCUMENT = 1
macdef SEARCH_IDLE = 0
macdef SEARCH_RUNNING = 1
macdef SEARCH_PARTIAL = 2
macdef SEARCH_UNAVAILABLE = 3
macdef SEARCH_WORK_BUDGET_NS = 4000000L
macdef SEARCH_FLASH_DURATION_NS = UI_NAVIGATION_FLASH_NS
typedef SearchGeometry = @{buttonTop=int,buttonHeight=int,buttonWidth=int,secondX=int,secondY=int,
  queryTop=int,queryHeight=int,statusTop=int,resultsTop=int,rowHeight=int,rows=int}
fun search_geometry(line_height: int,width: int,height: int): SearchGeometry
fun search_geometry_ex(line_height: int,topbar_h: int,width: int,height: int): SearchGeometry
(* SEARCH_SCOPE_VAULT or SEARCH_SCOPE_DOCUMENT for the scope button under (x, y), or ~1 when there is none. *)
fun search_scope_hit(geometry: SearchGeometry,x: int,y: int): [r:int | r >= ~1; r <= 1] int(r)
(* The result row (scroll + visible row) under y, or ~1 when y is outside the visible rows or the
   geometry or scroll is invalid (logged). *)
fun search_visible_hit(geometry: SearchGeometry,y: int,scroll: int): [r:int | r >= ~1] int(r)
(* Milliseconds until the flash ends (rounded up), 0 once it has ended, or ~1 when no flash is set. *)
fun search_flash_wait(now: lint,deadline: lint): [r:int | r >= ~1] int(r)
fun literal_pattern_open_default(query: !Buf): Option_vt(LiteralPattern)

fun search_dir(path: !Buf, q: !Buf, hits: &Buf >> _, hmeta: &Buf >> _, hn: &int >> _, depth: int): void
fun refresh_search(vault: !Buf, q: !Buf, hits: &Buf >> _, hmeta: &Buf >> _, hn: &int >> _): void
(* True when the row's file header was found: its path is then in dst (empty otherwise). *)
fun find_hit_file(hmeta: &Buf >> _, hits: !Buf, row: int, dst: &Buf >> _): bool
(* The drawn width in pixels; 0 when n <= 0 draws nothing. *)
fun hit_text(hits: !Buf, off: int, n: int, f: !Font, r: !Rend, x: int, y: int, c: uint): [w:nat] int(w)
(* Path of the generated case map literal patterns are compiled with. *)
fun search_case_map_path(dst: &Buf >> _): void
