(* The shell side of the tab list's effects (ui_tab.sats, Ingress phase 6): each request the
   tab list returns is answered through the door and handed back to it. The tab list
   decides what to read or write; this file only runs the requests. *)

(* Image or note: by the name, or by the file's first bytes when the name cannot tell. *)
fun app_is_image(pf: !Ingress | path: !Buf): bool =
  case+ image_by_name(path) of
  | ~Some_vt(known) => known
  | ~None_vt() => image_by_state(path, answer_note_state(ingress_answer(pf | NeedNoteState(need_path_of(path), true))))

(* The open loop: the index of TabOpen(s) falls with each request. *)
fun app_tab_open_run{s:nat} .<s>. (pf: !Ingress | ts: Tabs, idx: int, path: Buf, step: TabOpen(s), kept: &ClosedDocs >> _): Tabs =
  case+ step of
  | ~TabOpenCheck(n) => (case+ tabs_open_checked(ingress_clock(pf | ), ts, idx, path, closed_docs_on(kept), ingress_answer(pf | n)) of
    | ~TabOpenedDone(ts2) => ts2
    | ~TabOpenedAsk(ts2, path2, next) => app_tab_open_run(pf | ts2, idx, path2, next, kept))
  | ~TabOpenKept(n) => (case+ tabs_open_kept_stamped(ts, path, kept, ingress_answer(pf | n)) of
    | ~TabOpenedDone(ts2) => ts2
    | ~TabOpenedAsk(ts2, path2, next) => app_tab_open_run(pf | ts2, idx, path2, next, kept))
  | ~TabOpenNote(n) => tabs_open_note(ingress_clock(pf | ), ts, idx, path, ingress_answer(pf | n))

(* Opens path in a tab at idx (replacing tab idx, appended past the end); a store that keeps
   closed documents lends one when its file is unchanged. *)
fun app_tabs_open_at_kept(pf: !Ingress | ts: Tabs, idx: int, path: Buf, kept: &ClosedDocs >> _): Tabs = let
  val step = tab_open_plan(path, closed_docs_on(kept))
in app_tab_open_run(pf | ts, idx, path, step, kept) end

fun app_tabs_open_kept(pf: !Ingress | ts: Tabs, path: Buf, kept: &ClosedDocs >> _): Tabs =
  app_tabs_open_at_kept(pf | ts, ~1, path, kept)

(* An open that reuses no kept document. *)
fun app_tabs_open_at(pf: !Ingress | ts: Tabs, idx: int, path: Buf): Tabs = let
  var none = closed_docs_make(false)
  val r = app_tabs_open_at_kept(pf | ts, idx, path, none)
  val () = closed_docs_free(none)
in r end

fun app_tabs_open(pf: !Ingress | ts: Tabs, path: Buf): Tabs = app_tabs_open_at(pf | ts, ~1, path)

(* What a save did: whether the tab's text is safe on disk (nothing to write counts), and
   whether the tab is an image. *)
typedef TabSaved = @{saved=bool,image=bool}

fun app_tab_save_run(pf: !Ingress | ts: !Tabs, idx: int, step: TabSave, all: bool, flush: bool): TabSaved =
  case+ step of
  | ~TabSaveNothing(image) => @{saved=true,image=image}
  | ~TabSaveWrite(n) => @{saved=tabs_save_done(ts, idx, ingress_answer(pf | n)),image=false}
  | ~TabSaveCheck(n) => let
      val a = ingress_answer(pf | n)
      val next = (if flush then tabs_flush_checked(ts, idx, all, a) else tabs_save_checked(ts, idx, a)): TabSave
    in case+ next of
      | ~TabSaveNothing(image) => @{saved=true,image=image}
      | ~TabSaveWrite(w) => @{saved=tabs_save_done(ts, idx, ingress_answer(pf | w)),image=false}
      | ~TabSaveCheck(again) => let
          (* a checked save names no second check; one would be a fault of the tab list *)
          val () = need_free(again)
          val () = println!("event=tab_save status=rejected reason=second_check index=", idx)
        in @{saved=false,image=false} end
    end

(* The physical save of tab idx (the note written, its unsaved copy removed). *)
fun app_tab_save(pf: !Ingress | ts: !Tabs, idx: int): TabSaved =
  app_tab_save_run(pf | ts, idx, tabs_save_plan(ts, idx), false, false)

fun app_tabs_sync(pf: !Ingress | ts: !Tabs, idx: int): void = let
  val r = app_tab_save(pf | ts, idx)
in if r.saved then () else () end

(* Closing tab i saves it first; a tab whose save failed stays open. *)
fun app_tabs_drop(pf: !Ingress | ts: Tabs, i: int): Tabs = let
  val r = app_tab_save(pf | ts, i)
in tabs_drop_saved(ts, i, r.saved) end

fun app_tabs_drop_kept(pf: !Ingress | ts: Tabs, i: int, kept: &ClosedDocs >> _): Tabs = let
  val r = app_tab_save(pf | ts, i)
  val stamp = (case+ tabs_keep_plan(ts, i, r.saved, r.image, kept) of
    | ~None_vt() => None_vt()
    | ~Some_vt(n) => Some_vt(ingress_answer(pf | n))): Option_vt(Answer(nk_stamp))
in tabs_drop_kept_saved(ts, i, r.saved, kept, stamp) end

fun app_tabs_flush_from{n,i:nat | i <= n} .<n - i>. (pf: !Ingress | ts: !Tabs, n: int(n), i: int(i), vault: !Buf, all: bool): void =
  if i >= n then ()
  else let
    val r = app_tab_save_run(pf | ts, i, tabs_flush_plan(ts, i, vault, all), all, true)
  in if r.saved then app_tabs_flush_from(pf | ts, n, i + 1, vault, all) else app_tabs_flush_from(pf | ts, n, i + 1, vault, all) end

(* Every tab, its path resolved under the vault first: all writes every one (an explicit
   save), else only those whose file is missing or has an unsaved copy (on exit). *)
fun app_tabs_flush(pf: !Ingress | ts: Tabs, vault: !Buf, all: bool): Tabs = let
  val () = app_tabs_flush_from(pf | ts, tabs_len(ts), 0, vault, all)
in ts end

fun app_tabs_ensure_paths(pf: !Ingress | ts: Tabs, vault: !Buf): Tabs = app_tabs_flush(pf | ts, vault, true)
fun app_tabs_flush_paths(pf: !Ingress | ts: Tabs, vault: !Buf): Tabs = app_tabs_flush(pf | ts, vault, false)

fun app_tabs_save_all_from{n,i:nat | i <= n} .<n - i>. (pf: !Ingress | ts: !Tabs, n: int(n), i: int(i)): void =
  if i >= n then ()
  else let val r = app_tab_save(pf | ts, i) in
    if r.saved then app_tabs_save_all_from(pf | ts, n, i + 1) else app_tabs_save_all_from(pf | ts, n, i + 1) end

fun app_tabs_save_all_physical(pf: !Ingress | ts: !Tabs): void = app_tabs_save_all_from(pf | ts, tabs_len(ts), 0)
