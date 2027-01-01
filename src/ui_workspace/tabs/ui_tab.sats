staload "mem.sats"
staload "flag.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "foundation/instant.sats"
staload "foundation/work_tally.sats"
staload "effect/need.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "win/text_field.sats"

(* At most TABS_MAX tabs are open: a tab past it is not opened. The bound keeps every tab index
   and every index walk inside an int. *)
#define TABS_MAX 65536
stadef TABS_MAX = 65536

(* The tab list, indexed by its length: every walker terminates on n, and n <= TABS_MAX. *)
datavtype TabList(n:int) =
    | TNil(0) of ()
    | {n,dn,dt:nat | n < TABS_MAX} TCons(n + 1) of (DocOf(dn, dt), Buf, Buf, DocY, TabList(n))

vtypedef Tabs = [n:nat] TabList(n)

(* A tab number, node or byte offset, or ~1 when it names nothing. *)
typedef TabIx = [k:int | ~1 <= k] int(k)

(* Documents of closed tabs, kept whole (text, AST, rows, layout), newest first.
   A tab is saved before it closes, so the file stamp taken right after closing
   identifies the kept content exactly; a reopen of the unchanged file reuses
   the document, any later change on disk drops it. At most
   CLOSED_DOCS_MAX_ENTRIES documents and CLOSED_DOCS_BUDGET_BYTES (estimated). *)
datavtype ClosedDocList(n:int) =
    | ClosedNone(0) of ()
    (* A store that keeps nothing: closing frees the document, opening reads the file. *)
    | ClosedOff(0) of ()
    | {n,dn,dt:nat} ClosedKept(n + 1) of (
          Buf,
          FileStamp,
          intGte(0),
          DocOf(dn, dt),
          ClosedDocList(n)
      )

vtypedef ClosedDocs = [n:nat] ClosedDocList(n)

fun closed_docs_make(keep: Toggle):<> ClosedDocs
(* A document let go leaves its work (doc_free): these hand it to the caller, which publishes it. *)
fun closed_docs_free(kept: ClosedDocs):<1> PendingWork
(* Drops the oldest entries past count documents or bytes (estimated) of them; ~1 bytes keeps
   nothing. *)
fun closed_docs_trim(kept: &ClosedDocs >> _, count: Nat, bytes: TabIx):<1> PendingWork
(* The number of kept documents (at most CLOSED_DOCS_MAX_ENTRIES). *)
fun closed_docs_count(kept: !ClosedDocs):<> [c:nat] int(c)
(* A document that left its tab without closing it (another note took the tab), nothing of it
   unwritten: kept under the stamp of the note at path, freed when there is none. *)
fun closed_docs_keep(
    kept: &ClosedDocs >> _,
    doc: Doc,
    path: !Buf,
    a: Answer(nk_stamp)
):<1> PendingWork
(* The own-write stamp of the document kept for path (doc_own_write_take), none without one. *)
fun closed_docs_own_write_take(kept: !ClosedDocs, path: !Buf):<1> Option_vt(FileStamp)
(* The document kept for path is let go: another program changed its note. *)
fun closed_docs_forget(kept: &ClosedDocs >> _, path: !Buf):<1> PendingWork
(* Whether the store keeps documents (a store made with closed_docs_make(false), the
   shell read ANTHRACITE_TAB_CACHE=0, keeps nothing). *)
fun closed_docs_on(kept: !ClosedDocs):<> bool

(* ---- Effects of the tab list (Ingress phase 6) --------------------------------------

   The tab list reads and writes nothing itself. Opening a tab, saving one and closing one
   are resumable steps: each returns the request it needs (effect/need.sats), the shell
   answers it through the door (src/ui_workspace/application) and resumes with the answer.

   Opening: tab_open_plan names the first request for a path: NeedNoteState when the name
   does not tell an image from a note (or to see that an image is there), NeedStamp when a
   kept document of the note may be reused, NeedNote otherwise. The index of TabOpen(s) is
   the number of requests still possible after this one, so the shell's loop ends. A tab
   opened at idx replaces tab idx when there is one and is appended otherwise. *)
datavtype TabOpen(int) =
    | TabOpenCheck(2) of (Need(nk_state))
    | TabOpenKept(1) of (Need(nk_stamp))
    | TabOpenNote(0) of (Need(nk_note))

(* A tab put in the list (added, appended, copied); a tab whose place another took, with the document
   it held and that document's path; nothing to put, because the
   image is not there or the note could not be loaded; or a tab refused because the list already
   holds TABS_MAX tabs. The last two keep the list as it was, free the tab's cells and carry the
   work its document left. The shell logs a refusal (event=tab_open status=rejected
   reason=tab_limit). *)
datavtype TabsPut =
    | TabsPutDone of (Tabs)
    | TabsPutReplaced of (Tabs, Doc, Buf)
    | TabsPutNone of (Tabs, PendingWork)
    | TabsPutFull of (Tabs, PendingWork)

datavtype TabOpened(int) =
    | {s:nat} TabOpenedDone(s) of (TabsPut)
    | {s,r:nat | r < s} TabOpenedAsk(s) of (Tabs, Buf, TabOpen(r))

(* use_kept: look for a kept document first (closed_docs_on of the store, false for an
   open that never reuses one). *)
fun tab_open_plan(path: !Buf, use_kept: Toggle):<1> [s:nat | s <= 2] TabOpen(s)
(* An image opens as a tab without text when its file is there (else nothing opens); a note
   goes on to its next request. *)
fun tabs_open_checked(
    ts: Tabs,
    idx: TabIx,
    path: Buf,
    use_kept: Toggle,
    a: Answer(nk_state)
):<1> TabOpened(2)
(* The kept document when its file is unchanged, else the note is asked for. left: the work of a
   document let go is added to it, here and where a tab closes. *)
fun tabs_open_kept_stamped(
    ts: Tabs,
    idx: TabIx,
    path: Buf,
    kept: &ClosedDocs >> _,
    a: Answer(nk_stamp),
    left: &PendingWork >> _
):<1> TabOpened(1)
(* A note loaded into doc (doc_load_read; the shell logs the load): a note that is there but was
   not loaded opens nothing (doc and path are freed); a missing note opens the empty document
   for the new file. *)
fun tabs_open_loaded(ts: Tabs, idx: TabIx, path: Buf, doc: Doc, load: DocLoad):<1> TabsPut

(* Saving tab idx: nothing to write (no such tab, no path, an image), a check of whether the
   path is an image (or, for a flush, whether it changed), or the write of its text. *)
datavtype TabSave =
    (* nothing to write; true when the tab is an image *)
    | TabSaveNothing of (bool)
    | TabSaveCheck of (Need(nk_state))
    | TabSaveWrite of (Need(nk_write))

fun tabs_save_plan(ts: !Tabs, idx: TabIx):<1> TabSave
fun tabs_save_checked(ts: !Tabs, idx: TabIx, a: Answer(nk_state)):<1> TabSave
(* The flush of tab idx before it is written: its path is first resolved under the vault
   (an untitled tab becomes vault/title.md); all: every tab is written (an explicit save),
   else only one whose file is missing or has an unsaved copy (on exit), and an untitled
   tab without text is never written. *)
fun tabs_flush_plan(ts: !Tabs, idx: TabIx, vault: !Buf, all: Toggle):<1> TabSave
fun tabs_flush_checked(ts: !Tabs, idx: TabIx, all: Toggle, a: Answer(nk_state)):<1> TabSave

(* Closing tab i after its save: a tab whose save failed stays open (no data is lost). *)
fun tabs_drop_saved(ts: Tabs, i: Nat, saved: Toggle, left: &PendingWork >> _):<1> Tabs
(* Closing tab i into the store: the stamp of its saved file is asked first (none for an
   image, a failed save or a store that keeps nothing); the document is kept under it. *)
fun tabs_keep_plan(
    ts: !Tabs,
    i: TabIx,
    saved: bool,
    image: bool,
    kept: !ClosedDocs
):<1> Option_vt(Need(nk_stamp))
fun tabs_drop_kept_saved(
    ts: Tabs,
    i: TabIx,
    saved: Toggle,
    kept: &ClosedDocs >> _,
    stamp: Option_vt(Answer(nk_stamp)),
    left: &PendingWork >> _
):<1> Tabs

(* The bytes of p after the prefix pfx (a whole path segment: the prefix is p itself or is followed
   by a slash), ~1 when pfx is not a prefix of p. *)
fun tab_path_tail(p: !Buf, pfx: !Buf):<> [k:int | ~1 <= k; k <= SZ_MAX] int(k)

(* The path p under the prefix old_p (tab_path_tail gave the tail) moved under new_p. *)
fun tab_path_moved{k:nat | k <= SZ_MAX}(p: !Buf, tail: int(k), old_p: !Buf, new_p: !Buf):<1> Buf

(* The work the documents left. *)
fun tabs_free(ts: Tabs):<1> PendingWork
fun tabs_len{n:nat}(ts: !TabList(n)):<1> [n <= TABS_MAX] int(n)
(* The bound of a list, read off its first cell (no walk). *)
fun tabs_bounded{n:nat}(ts: !TabList(n)):<> [n <= TABS_MAX] void
fun tabs_add(ts: Tabs, doc: Doc, path: Buf, title: Buf):<1> TabsPut
fun tabs_replace(ts: Tabs, idx: TabIx, doc: Doc, path: Buf, title: Buf):<1> TabsPut
fun tabs_append(ts: Tabs, doc: Doc, path: Buf, title: Buf, sc: DocY):<1> TabsPut
fun tabs_cmd(ts: Tabs, idx: TabIx, cmd: Cmd):<1> Tabs
(* A page command (move or select, up or down) by lines lines; any other cmd does nothing. *)
fun tabs_page{k:nat}(ts: Tabs, idx: TabIx, cmd: Cmd, lines: int(k)):<1> Tabs
fun tabs_ins(ts: Tabs, idx: TabIx, p: ptr, n: Nat):<1> Tabs
(* Inserts the first n bytes of b, which lie within its capacity. *)
fun tabs_ins_buf{l,n:nat | n <= l}(ts: Tabs, idx: TabIx, b: !BufN(l), n: int(n)):<1> Tabs
(* Inserts the bytes of b (its length, proven within its capacity) at the caret of tab idx. *)
fun tabs_ins_bytes{n:nat}(ts: Tabs, idx: TabIx, b: !BufN(n)):<1> Tabs
(* Tab idx scrolled by dv pixels (negative upward), inside 0..lim. *)
fun tabs_scroll(ts: Tabs, idx: TabIx, dv: Px, lim: DocY):<1> Tabs
(* The scroll offset of tab idx in pixels; 0 when there is no such tab. *)
fun tabs_get_scroll(ts: !Tabs, idx: TabIx):<1> DocY
fun tabs_set_scroll(ts: Tabs, idx: TabIx, sc: DocYD):<1> Tabs
(* Where the view of a tab starts, as a line (doc_place_of): it still names that line when those above it change their height.
   tabs_place_top is that place in pixels as the lines are laid out now; the next frame of tabs_to_place starts there. *)
fun tabs_get_place(ts: !Tabs, idx: TabIx):<1> DocPlace
fun tabs_place_top(ts: !Tabs, idx: TabIx, place: DocPlace):<1> DocY
fun tabs_to_place(ts: Tabs, idx: TabIx, place: DocPlace):<1> Tabs
fun tabs_set_caret(ts: Tabs, idx: TabIx, c: Nat):<1> Tabs
(* The next frame shows the caret, as after a key. *)
fun tabs_follow(ts: Tabs, idx: TabIx):<1> Tabs
(* What a keyboard outside the program sees of the tab's text (win/text_field.sats): dst becomes the window around the
   caret, the one of len bytes from at on while that is one still. *)
fun tabs_field(ts: !Tabs, idx: TabIx, at: Nat, len: Nat, dst: &Buf >> _):<1> FieldPlace
(* What that keyboard did: the bytes [start, finish) become text, and the selection goes from anchor to caret. *)
fun tabs_field_edit(ts: Tabs, idx: TabIx, edit: FieldEdit, text: !Buf):<1> Tabs
(* dst becomes the beginning of the tab's text, whole characters of at most so many bytes. *)
fun tabs_head(ts: !Tabs, idx: TabIx, most: natLte(4096), dst: &Buf >> _):<1> void
(* Whether that text is read as Markdown; On when there is no such tab. *)
fun tabs_is_md(ts: !Tabs, idx: TabIx):<1> Toggle
fun tabs_get_path(ts: !Tabs, idx: TabIx, dst: &Buf >> _):<1> void
fun tabs_get_title(ts: !Tabs, idx: TabIx, dst: &Buf >> _):<1> void
fun tabs_rename_prefix(ts: Tabs, old_p: !Buf, new_p: !Buf):<1> Tabs
fun tabs_copy(ts: !Tabs, idx: TabIx, dst: &Buf >> _):<1> void
fun tabs_move(ts: Tabs, from_i: TabIx, to_i: TabIx):<1> Tabs
fun tabs_clone_tab(ts: Tabs, idx: TabIx):<1> TabsPut
fun tabs_toggle(ts: Tabs, idx: TabIx, ni: TabIx):<1> Tabs
fun tabs_toggle_deep(ts: Tabs, idx: TabIx, ni: TabIx):<1> Tabs
fun tabs_toggle_task(ts: Tabs, idx: TabIx, ni: TabIx):<1> Tabs

(* What a jump to a search result did: done (also when there is no tab idx), or why it was refused;
   the shell reports a refusal. *)
datavtype TabJump =
    | TabJumpDone of ()
    | TabJumpNoLines of ()
    | TabJumpLineEndBeforeStart of (DocLine) (* line *)

(* The caret goes col bytes into line (the last line when there are fewer) and the mlen bytes after it
   flash; both stop at the line's end. *)
fun tabs_jump_span(ts: !Tabs, idx: TabIx, line: Nat, col: Nat, mlen: Nat, now: Instant):<1> TabJump
fun tabs_select_word_at(ts: Tabs, idx: TabIx, pos: Nat):<1> Tabs
(* The selection goes from anchor to caret, each held in the text. *)
fun tabs_select_span(ts: Tabs, idx: TabIx, anchor: Nat, caret: Nat):<1> Tabs
(* The index of the tab whose path is p, or ~1 when no tab has it. *)
fun tabs_find_path(ts: !Tabs, p: !Buf):<1> [r:int | r >= ~1] int(r)
(* The caret byte offset of tab idx; 0 when there is no such tab. *)
fun tabs_caret(ts: !Tabs, idx: TabIx):<1> [p:nat] int(p)
(* The selection anchor byte offset of tab idx; 0 when there is no such tab. *)
fun tabs_anchor(ts: !Tabs, idx: TabIx):<1> [p:nat] int(p)
(* 1 when a tab with path p is open and its text was copied into dst, else 0. *)
fun tabs_copy_doc_text{n:nat}(ts: !TabList(n), p: !Buf, dst: &Buf >> _):<1> [r:nat | r <= 1] int(r)
fun tabs_sync_cursor_focus(ts: !Tabs, focused: bool, active_idx: TabIx):<!wrt> void
fun tabs_wrap(ts: Tabs, idx: TabIx, pre: string, plen: Sz, suf: string, suflen: Sz):<1> Tabs

(* A line prefix is a short literal ("- ", "### "…): its length is the string's static length. *)
stadef LINE_PREFIX_MAX = 8

fun tabs_set_line_prefix{n:nat | n <= LINE_PREFIX_MAX}(
    ts: Tabs,
    idx: TabIx,
    pre: string(n)
):<1> Tabs
(* The tab at i is that of the file target or, when target is a directory, of a file below it. *)
fun tabs_is_of(ts: !Tabs, i: Nat, target: !Buf, is_dir: Toggle):<1> bool
