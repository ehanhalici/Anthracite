staload "mem.sats"
staload "foundation/instant.sats"
staload "effect/need.sats"
staload "data_ast/document/doc.sats"
staload "os/file_stamp.sats"
staload "ui_workspace/commands/ui_cmd.sats"

(* The tab list, indexed by its length: every walker terminates on n. *)
datavtype TabList(n:int) =
  | TNil(0) of ()
  | {n,dn,dt:nat} TCons(n+1) of (DocOf(dn, dt), Buf, Buf, int, TabList(n))
vtypedef Tabs = [n:nat] TabList(n)

datavtype Pair = PAIR of (Tabs, Tabs)

(* Documents of closed tabs, kept whole (text, AST, rows, layout), newest first.
   A tab is saved before it closes, so the file stamp taken right after closing
   identifies the kept content exactly; a reopen of the unchanged file reuses
   the document, any later change on disk drops it. At most
   CLOSED_DOCS_MAX_ENTRIES documents and CLOSED_DOCS_BUDGET_BYTES (estimated). *)
datavtype ClosedDocList(n:int) =
  | ClosedNone(0) of ()
  (* A store that keeps nothing: closing frees the document, opening reads the file. *)
  | ClosedOff(0) of ()
  | {n,dn,dt:nat} ClosedKept(n+1) of (Buf, FileStamp, int, DocOf(dn, dt), ClosedDocList(n))
vtypedef ClosedDocs = [n:nat] ClosedDocList(n)
fun closed_docs_make(keep: bool): ClosedDocs
fun closed_docs_free(kept: ClosedDocs): void
(* The number of kept documents (at most CLOSED_DOCS_MAX_ENTRIES). *)
fun closed_docs_count(kept: !ClosedDocs): [c:nat] int(c)
(* Same as tabs_drop / tabs_open, but closing keeps the document and opening
   reuses a kept one. A store made with closed_docs_make(false) (the shell read
   ANTHRACITE_TAB_CACHE=0) keeps nothing. *)
fun tabs_drop_kept(ts: Tabs, i: int, kept: &ClosedDocs >> _): Tabs
fun tabs_open_kept(ts: Tabs, path: Buf, kept: &ClosedDocs >> _): Tabs

fun tabs_free(ts: Tabs): void
fun tabs_len(ts: !Tabs): [n:nat] int(n)
fun tabs_drop(ts: Tabs, i: int): Tabs
fun tabs_add(ts: Tabs, doc: Doc, path: Buf, title: Buf): Tabs
fun tabs_replace(ts: Tabs, idx: int, doc: Doc, path: Buf, title: Buf): Tabs
fun tabs_append(ts: Tabs, doc: Doc, path: Buf, title: Buf, sc: int): Tabs
fun tabs_cmd(ts: Tabs, idx: int, cmd: Cmd): Tabs
fun tabs_ins(ts: Tabs, idx: int, p: ptr, n: int): Tabs
fun tabs_ins_buf(ts: Tabs, idx: int, b: !Buf, n: int): Tabs
(* Inserts the bytes of b (its length, proven within its capacity) at the caret of tab idx. *)
fun tabs_ins_bytes{n:nat}(ts: Tabs, idx: int, b: !BufN(n)): Tabs
fun tabs_scroll(ts: Tabs, idx: int, dv: int, lim: int): Tabs
(* The scroll offset of tab idx in pixels; 0 when there is no such tab. Every scroll writer clamps at 0 except
   tabs_append, so a negative stored offset (a corrupt session file) is logged and read as 0. *)
fun tabs_get_scroll(ts: !Tabs, idx: int): [s:nat] int(s)
fun tabs_set_scroll(ts: Tabs, idx: int, sc: int): Tabs
fun tabs_set_caret(ts: Tabs, idx: int, c: int): Tabs
fun tabs_get_path(ts: !Tabs, idx: int, dst: &Buf >> _): void
fun tabs_get_title(ts: !Tabs, idx: int, dst: &Buf >> _): void
fun tabs_rename_prefix(ts: Tabs, old_p: !Buf, new_p: !Buf): Tabs
fun tabs_copy(ts: !Tabs, idx: int, dst: &Buf >> _): void
fun tabs_open(ts: Tabs, path: Buf): Tabs
fun tabs_open_at(ts: Tabs, idx: int, path: Buf): Tabs
(* tabs_open_at for a note whose bytes the shell already read through the ingress door
   (a NoteText is valid UTF-8): the document is built from them, nothing is read here. *)
fun tabs_open_note_at(ts: Tabs, idx: int, path: Buf, note: NoteText): Tabs
fun tabs_detach(ts: Tabs, i: int): Pair
fun tabs_link(one: Tabs, ts: Tabs): Tabs
fun tabs_insert(ts: Tabs, i: int, one: Tabs): Tabs
fun tabs_move(ts: Tabs, from_i: int, to_i: int): Tabs
fun tabs_clone_tab(ts: Tabs, idx: int): Tabs
fun tabs_toggle(ts: Tabs, idx: int, ni: int): Tabs
fun tabs_toggle_deep(ts: Tabs, idx: int, ni: int): Tabs
fun tabs_toggle_task(ts: Tabs, idx: int, ni: int): Tabs
fun tabs_sync_vfs(ts: !Tabs, idx: int): void
fun tabs_save_all_physical(ts: !Tabs): void
fun tabs_ensure_paths(ts: Tabs, vault: !Buf): Tabs
fun tabs_flush_paths(ts: Tabs, vault: !Buf): Tabs
fun touch_doc(d: &Doc >> Doc): void
(* now: the time of the jump (the shell's clock reading); the jumped-to line flashes from it. *)
fun tabs_jump(ts: Tabs, idx: int, line: int, col: int, now: Instant): Tabs
fun tabs_jump_span(ts: Tabs, idx: int, line: int, col: int, mlen: int, now: Instant): Tabs
(* The byte offset of the next match of q in tab idx, or ~1 when there is none (or no such tab). *)
fun tabs_find_doc(ts: !Tabs, idx: int, q: !Buf, from: int, dir: int): [r:int | r >= ~1] int(r)
fun tabs_select_range(ts: Tabs, idx: int, st: int, en: int): Tabs
fun tabs_select_word_at(ts: Tabs, idx: int, pos: int): Tabs
(* The index of the tab whose path is p, or ~1 when no tab has it. *)
fun tabs_find_path(ts: !Tabs, p: !Buf): [r:int | r >= ~1] int(r)
(* The caret byte offset of tab idx; 0 when there is no such tab. *)
fun tabs_caret(ts: !Tabs, idx: int): [p:nat] int(p)
(* The selection anchor byte offset of tab idx; 0 when there is no such tab. *)
fun tabs_anchor(ts: !Tabs, idx: int): [p:nat] int(p)
(* 1 when a tab with path p is open and its text was copied into dst, else 0. *)
fun tabs_copy_doc_text{n:nat}(ts: !TabList(n), p: !Buf, dst: &Buf >> _): [r:nat | r <= 1] int(r)
fun tabs_sync_cursor_focus(ts: !Tabs, focused: bool, active_idx: int): void
fun tabs_wrap(ts: Tabs, idx: int, pre: string, plen: int, suf: string, suflen: int): Tabs
fun tabs_set_line_prefix(ts: Tabs, idx: int, pre: string, plen: int): Tabs
fun tabs_discard_matching(ts: Tabs, target: !Buf, is_dir: bool): Tabs
