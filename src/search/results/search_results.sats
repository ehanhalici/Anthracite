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

typedef SearchAppendResult = @{
    matches = int,
    truncated = bool
}

fun search_append_matches(
    source: !Buf,
    path: !Buf,
    pattern: !LiteralPattern,
    file: int,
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
    file: int,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _,
    r: FileRead
):<1> SearchAppendResult
(* Rows currently shown (headers and the matches of expanded groups). *)
fun search_visible_count(metadata: !Buf, collapsed: !Buf):<1> Sz
(* The metadata row shown at position visible; ~1 when there is none. *)
fn search_source_row(
    metadata: !Buf,
    collapsed: !Buf,
    visible: int
):<1> [r:int | ~1 <= r; r <= SZ_MAX] int(r)
fun search_toggle_group(metadata: !Buf, collapsed: &Buf >> _, row: int):<1> bool
fun search_row_is_header(metadata: !Buf, row: int):<1> bool
(* The next (direction >= 0) or previous match row, skipping headers; ~1 when there is none. *)
fn search_next_result(metadata: !Buf, current: int, direction: int):<1> [r:int | r >= ~1] int(r)
