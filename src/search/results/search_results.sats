staload "foundation/arith.sats"
staload "mem.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_file_cache.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"

macdef SEARCH_RESULT_WORDS = 4
macdef SEARCH_RESULT_MATCH = 0
macdef SEARCH_RESULT_TEXT = 1
macdef SEARCH_RESULT_LENGTH = 2
macdef SEARCH_RESULT_MATCH_LENGTH = 3
macdef SEARCH_RESULT_FILE_HEADER = ~1
macdef SEARCH_RESULT_LIMIT = 200

(* SEARCH_RESULT_LIMIT as a static number: the rows shown never pass it. *)
stadef RESULT_ROWS = 200
(* A count of result rows shown, at most SEARCH_RESULT_LIMIT. *)
typedef SearchRows = natLte(RESULT_ROWS)

macdef SEARCH_JUMP_WORDS = 3
macdef SEARCH_JUMP_FILE = 0
macdef SEARCH_JUMP_LINE = 1
macdef SEARCH_JUMP_COLUMN = 2

(* Why a file may have matches that are not among its rows. SearchSourceTooLarge: nothing in it was
   searched (LiteralSourceTooLarge); the shell logs it (search_cut_log). *)
datatype SearchCut =
    | SearchWhole
    | SearchCutShort
    | SearchSourceTooLarge

fn is_search_cut(cut: SearchCut):<> bool

typedef SearchAppendResult = @{
    matches = Nat,
    cut = SearchCut
}

(* One result row as the search holds it: where the match starts in the row's text
   (SEARCH_RESULT_FILE_HEADER for a file header row), its text (text_length bytes at text_offset of the text beside it),
   the length of the match (of a header: the count of its matches), and where it is in the file. *)
typedef SearchRow = @{
    match = [m:int | m >= ~1] int(m),
    text_offset = Sz,
    text_length = Sz,
    match_length = Nat,
    line = Nat,
    column = Nat
}

(* The most rows a store holds: their bytes fit a size. *)
stadef STORE_ROWS = 33554432

(* r rows in an array of m slots, which grows by doubling. Rows are only added, so a row number
   below r stays one. *)
datavtype SearchStoreOf(r:int) =
    {l:addr}{m:nat | r <= m; m <= STORE_ROWS} SearchStoreOf(r) of (
        arrayptr(SearchRow, l, m),
        int(m),
        int(r)
    )

vtypedef SearchStore = [r:nat] SearchStoreOf(r)

fun search_store_make():<1> SearchStoreOf(0)
fun search_store_free{r:nat}(store: SearchStoreOf(r)):<1> void
fn search_store_count{r:nat}(store: !SearchStoreOf(r)):<> [r <= STORE_ROWS] int(r)
fun search_store_row{r,i:nat | i < r}(store: !SearchStoreOf(r), row: int(i)):<> SearchRow

(* What a file added to a store: k rows (its header, then its matches; none without a match). *)
typedef SearchStored(k:int) = @{
    rows = int(k),
    result = SearchAppendResult
}

(* The rows of one file behind the r rows held, at most room of them; their text goes behind
   text. *)
fn search_store_matches{r,p:nat | p <= RESULT_ROWS; r + p <= STORE_ROWS}(
    source: !Buf,
    path: !Buf,
    pattern: !LiteralPattern,
    room: int(p),
    text: &Buf >> _,
    store: !SearchStoreOf(r) >> SearchStoreOf(r + k)
):<1> #[k:nat | k <= p] SearchStored(k)
(* The same from the count >= 1 ranges literal_collect found; without room for a header and a
   match the result is truncated. *)
fn search_ranges_store{c:pos}{r,p:nat | p <= RESULT_ROWS; r + p <= STORE_ROWS}(
    source: !Buf,
    path: !Buf,
    ranges: &Buf >> _,
    count: int(c),
    room: int(p),
    text: &Buf >> _,
    store: !SearchStoreOf(r) >> SearchStoreOf(r + k)
):<1> #[k:nat | k <= p] SearchStored(k)

(* A distance between two text offsets. *)
typedef SearchShift = [s:int | ~SZ_MAX <= s; s <= SZ_MAX] int(s)

(* The k rows of store from first on, a file's header and its matches, written as the words of
   the panel's tables from row at on: the text offsets moved by shift, the header's count k - 1. *)
fn search_rows_publish{r,f,k,a:nat | f + k <= r; r <= STORE_ROWS; k >= 1; a + k <= RESULT_ROWS}(
    store: !SearchStoreOf(r),
    first: int(f),
    count: int(k),
    file: Nat,
    shift: SearchShift,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    at: int(a)
):<1> void

fun search_append_matches(
    source: !Buf,
    path: !Buf,
    pattern: !LiteralPattern,
    file: Nat,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
):<1> SearchAppendResult
(* A file is searched in its open tab's text when a tab has it (search_tab_text), else in the
   source the shell read (its unsaved copy first, at most LITERAL_SOURCE_LIMIT_BYTES): the
   request search_source_need, then search_append_read (a source that cannot be read is a
   file cut short). The worker's cached path asks the source stamp first
   (search_source_stamp_need) and reads only on a cache miss. *)
fun search_tab_text{n:nat}(path: !Buf, tabs: !TabList(n)):<1> Option_vt(Buf)
(* The requests own the path (it comes back with the answer). *)
fun search_source_need(path: Buf):<1> Need(nk_srcfile)
fun search_source_stamp_need(path: Buf):<1> Need(nk_source)
(* The read for a cache miss: the file the stamp named. *)
fun search_source_read_need(path: Buf, stamp: SourceStamp):<1> Need(nk_srcfile)
fun search_append_read(
    path: !Buf,
    pattern: !LiteralPattern,
    file: Nat,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _,
    r: FileRead
):<1> SearchAppendResult
(* Rows currently shown (headers and the matches of expanded groups). *)
fun search_visible_count(metadata: !Buf, collapsed: !Buf):<1> Sz
(* The metadata row shown at position visible; ~1 when there is none. *)
fn search_source_row{v:int | v >= ~1}(
    metadata: !Buf,
    collapsed: !Buf,
    visible: int(v)
):<1> [r:int | ~1 <= r; r <= SZ_MAX] int(r)

(* A row a caller points at, ~1 for none; it may lie past a table that was made anew. *)
typedef SearchRowAt = [r:int | r >= ~1] int(r)

fun search_toggle_group(metadata: !Buf, collapsed: &Buf >> _, row: SearchRowAt):<1> bool
fun search_row_is_header(metadata: !Buf, row: SearchRowAt):<1> bool
(* The next (direction 0 or 1) or previous (~1) match row, skipping headers; ~1 when there is
   none. *)
fn search_next_result(
    metadata: !Buf,
    current: SearchRowAt,
    direction: intBtwe(~1, 1)
):<1> SearchRowAt
