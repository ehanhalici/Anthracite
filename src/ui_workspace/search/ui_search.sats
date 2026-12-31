staload "mem.sats"
staload "data_font/resources/font.sats"
staload "search/literal/literal_search.sats"
staload "ui_workspace/common/ui_common.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "foundation/arith.sats"

(* What a search looks in: every note of the vault, or the edited document. *)
datatype SearchScope =
    | SEARCH_SCOPE_VAULT
    | SEARCH_SCOPE_DOCUMENT

(* Where the search stands: IDLE none runs (the last one ended with every result), RUNNING, PARTIAL
   ended at the result limit or without a file, UNAVAILABLE the query could not be compiled. *)
datatype SearchState =
    | SEARCH_IDLE
    | SEARCH_RUNNING
    | SEARCH_PARTIAL
    | SEARCH_UNAVAILABLE

fun is_scope_vault(scope: SearchScope):<> bool
fun is_scope_document(scope: SearchScope):<> bool
fun search_scope_same(a: SearchScope, b: SearchScope):<> bool
fun is_search_running(state: SearchState):<> bool

macdef SEARCH_WORK_BUDGET_NS = 4000000LL
macdef SEARCH_FLASH_DURATION_NS = UI_NAVIGATION_FLASH_NS

(* Screen coordinates of the search panel: from a line height (PxSumNat), a top bar height
   (ChromeTopH) and the panel size (PxPos wide, PxNat tall) each offset is at most the top bar plus
   four line heights and their paddings, below SEARCH_PX_MAX. A result row is at least 15 pixels
   tall. *)
stadef SEARCH_PX_MAX = 5 * PX_SUM_MAX
typedef SearchPx = [v:nat | v <= SEARCH_PX_MAX] int(v)
typedef SearchRowH = [v:int | 15 <= v; v <= SEARCH_PX_MAX] int(v)

(* A place a pointer is compared with the panel at. *)
typedef SearchPoint = [v:int | ~SEARCH_PX_MAX <= v; v <= SEARCH_PX_MAX] int(v)

(* The query box shows at most this many rows of its text; it grows by rows that fit the panel,
   so by less than the panel's height. *)
macdef QUERY_ROWS_MAX = 5

typedef QueryRowsShown = [n:pos | n <= 5] int(n)
typedef SearchBoxH = [v:nat | v <= PX_SUM_MAX + PX_MAX + 8] int(v)

(* The two scope buttons are the halves of one bar (ui_segmented_pair): the second starts where the
   first ends, at secondX, and ends at buttonsEnd. *)
typedef SearchGeometry = @{
    buttonTop = SearchPx,
    buttonHeight = SearchPx,
    secondX = SearchPx,
    buttonsEnd = SearchPx,
    queryTop = SearchPx,
    queryHeight = SearchBoxH,
    queryRows = QueryRowsShown,
    queryLine = PxSumPos,
    statusTop = SearchPx,
    resultsTop = SearchPx,
    rowHeight = SearchRowH,
    rows = PxNat
}

fun search_geometry(line_height: PxSumNat, width: PxPos, height: PxNat):<1> SearchGeometry
(* query_rows: the rows the query wraps to. The box is as many rows tall, at least one and at most
   QUERY_ROWS_MAX, and no taller than leaves one result row in the panel; everything below it
   moves down with it. The buttons and the box are at least least tall. search_geometry is the panel of a one-row query. *)
fun search_geometry_ex(
    line_height: PxSumNat,
    topbar_h: ChromeTopH,
    width: PxPos,
    height: PxNat,
    query_rows: Nat,
    least: natLte(UI_TOUCH_SIZE)
):<1> SearchGeometry
(* The scope button under (x, y): 0 the first (the vault's), 1 the second (the document's), or ~1
   when there is none. *)
fun search_scope_hit(
    geometry: SearchGeometry,
    x: SearchPoint,
    y: SearchPoint
):<> [r:int | r >= ~1; r <= 1] int(r)
(* The scope a button chooses. *)
fun search_scope_of_button(button: natLte(1)):<> SearchScope
(* The result row (scroll + visible row) under y, or ~1 when y is outside the visible rows. *)
fun search_visible_hit(geometry: SearchGeometry, y: Int, scroll: Sz):<1> [r:int | r >= ~1] int(r)
(* The top of the result row's place under y, at or above y; the results top when y is above it. *)
fun search_row_top{y:int | y <= I32_MAX}(
    geometry: SearchGeometry,
    y: int(y)
):<1> [t:nat | t <= y || t <= SEARCH_PX_MAX] int(t)
(* Milliseconds until the flash ends (rounded up), 0 once it has ended, or ~1 when no flash is set. *)
fun search_flash_wait(now: Instant, deadline: Deadline):<> [r:int | r >= ~1; r <= 1000] int(r)

(* True when the row's file header was found: its path is then in dst (empty otherwise). *)
fun find_hit_file(hmeta: &Buf >> _, hits: !Buf, row: Int, dst: &Buf >> _):<1> bool
(* Path of the generated case map literal patterns are compiled with, in the text data
   directory generated (core_runtime text_engine_startup workspace_text_location). *)
fun search_case_map_path(generated: string, dst: &Buf >> _):<1> void
