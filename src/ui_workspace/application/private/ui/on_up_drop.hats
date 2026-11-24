fun on_up_drop(pf: !Ingress | s: &App_record >> _, f: !Font, r: !Rend, w: int, x: int, y: int): void =
  case+ s.drag of
  | DragNone() => ()
  | DragSplit() => save_app_session(s)
  | DragFile() => if ige(s.sel, 0) then on_up_move_file(pf | s, x, y, w) else ()
  | DragTab() => on_up_drag_tab(s, w, x, y)
  | DragEditor() => on_up_editor(pf | s, x, y)
  | DragDocScroll() => save_app_session(s)
  | DragTreeScroll() => ()
  | DragEditorPan() => save_app_session(s)
  | DragEditorFontSlider() => save_app_session(s)
  | DragDocFontSlider() => save_app_session(s)

fun on_up_clamp_active(s: &App_record >> _): void = let
  val n = tabs_len(s.tabs)
  (* clamp: closing the last tab leaves no tab to select (n = 0), so the active index stays 0 *)
  val () = if ige(s.active, n) then s.active := imax(0, isub(n, 1)) else ()
  val () = if ilt(s.active, 0) then s.active := 0 else ()
in
end

fun on_up(pf: !Ingress | a: !App, f: !Font, r: !Rend, ev: &event, w: int): void =
  case+ a of
  | @APP(s) => let
      val x = ev_x(ev)
      val y = ev_y(ev)
      val () = on_up_drop(pf | s, f, r, w, x, y)
      val () = s.drag := DragNone
      val () = s.tree_drag_pending := Off
      val () = s.dragi := ~1
      val () = s.downx := ~1
      val () = s.downy := ~1
      val () = app_fsm_step(s, ActEndSplitDrag())
      val () = on_up_clamp_active(s)
    in
      fold@(a)
    end

fun scroll_tree(s: &App_record >> _, delta: int, h: int): void = let
  (* clamp: a window shorter than the tree top leaves no rows (at least one is kept) *)
  val visible_rows = imax(1, idiv(imax(0, isub(h, tree_top_y_of(s))), tree_row_h(s.fontpx)))
  (* clamp: a tree with fewer rows than fit in the window has no scroll range *)
  val max_scroll = imax(0, isub(tree_visible_count(s), visible_rows))
in
  (* clamp: scrolling above the top stops at 0 *)
  s.treescroll := imax(0, imin(max_scroll, iadd(s.treescroll, delta)))
end

fun scroll_search(s: &App_record >> _, delta: int): void = let
  val total=search_visible_count(s.hmeta,s.ixq)
  (* clamp: fewer results than rows fit in the panel have no scroll range *)
  val max_scroll = imax(0, isub(total, s.search_layout.rows))
in
  (* clamp: scrolling above the first result stops at 0 *)
  s.hscroll := imax(0, imin(max_scroll, iadd(s.hscroll, delta)))
end

fun scroll_document(s: &App_record >> _, delta: int): void = let
  val idx = pane_of(s.focus, s.active, s.righti)
  val pane = if is_on(s.split) andalso is_on(s.focus) then 1 else 0
  val total_h = doc_pane_total_h(s, pane)
  (* clamp: a document shorter than the view has no scroll range *)
  val lim = if igt(total_h, 0) then imax(0, isub(total_h, imax(1, s.doc_vh))) else 100000
  val ts = s.tabs
  val () = s.tabs := TNil()
  val ph = s.tabs
  val () = s.tabs := tabs_scroll(ts, idx, delta, lim)
in
  tabs_free(ph)
end

fun wheel_editor(s: &App_record >> _, ev: &event, upward: bool): void = let
  val wcmd = keymap_resolve_wheel(s.keymap, ev)
in
  if is_cmd(wcmd, CMD_DOC_FONT_INCREASE) then apply_doc_font_delta(s, 2)
  else if is_cmd(wcmd, CMD_DOC_FONT_DECREASE) then apply_doc_font_delta(s, ~2)
  else scroll_document(s, if upward then ~48 else 48)
end

fun on_wheel(a: !App, ev: &event, h: int): void =
  case+ a of
  | @APP(s) => let
      val upward = is_btn(button_of(ev_button(ev)), BtnWheelUp)
      val delta = if upward then ~32 else 32
      val in_side = not(is_side_none(s.side)) andalso ilt(ev_x(ev), s.sidew) andalso ige(ev_y(ev), s.tb_h)
      val () = if in_side andalso is_side_search(s.side) then scroll_search(s, if upward then ~3 else 3)
        else if in_side andalso is_side_files(s.side) then scroll_tree(s, if upward then ~3 else 3, h)
        (* clamp: scrolling the settings above the top stops at 0, and a window taller than the settings has no range *)
        else if in_side andalso is_side_config(s.side) then s.settings_scroll := imax(0, imin(sidebar_config_max_scroll(s, h), iadd(s.settings_scroll, delta)))
        else if not(in_side) then wheel_editor(s, ev, upward)
        else ()
    in
      fold@(a)
    end

(* Compacts b[0, n) in place: j <= i < i + rem <= c keeps the read and the write proven. *)
fun sanitize_plain_paste_in{c,i,j,rem:nat | j <= i; i + rem <= c} .<rem>. (
  b: !BufN(c), i: int(i), j: int(j), rem: int(rem)
): [r:nat | r <= j + rem] int(r) =
  if rem = 0 then j
  else let
    val c = bufn_get(b, i)
    val keep = ige(c, 32) orelse ieq(c, 9) orelse ieq(c, 10)
  in
    if keep then let val () = bufn_set(b, j, c) in sanitize_plain_paste_in(b, i + 1, j + 1, rem - 1) end
    else sanitize_plain_paste_in(b, i + 1, j, rem - 1)
  end

(* The read count never exceeds the scratch capacity (plat_read_buf fills at most
   cap bytes); bufn_reserve states that as a static index (a no-op while it holds). *)
fun sanitize_plain_paste_m(b: &Buf >> _, n: int): int = let
  val [m:int] m = airlock_int(n)
in
  if m >= 0 then let
    val () = buf_index_var(b)
    val () = bufn_reserve(b, m)
    val r = sanitize_plain_paste_in(b, 0, 0, m)
    val () = buf_unindex_var(b)
  in r end
  else let
    val () = println! ("event=paste_plain status=rejected reason=negative_read_count")
  in 0 end
end

fun on_sel_paste(s: &App_record >> _, p: !Plat, ev: &event): void = let
  val cap = buf_cap(s.scratch)
  val raw_n = plat_read_buf(p, ev, s.scratch, cap)
  val n =
    if is_on(s.paste_plain) andalso igt(raw_n, 0) then
      sanitize_plain_paste_m(s.scratch, raw_n)
    else raw_n
  val idx = pane_of(s.focus, s.active, s.righti)
  val ts = s.tabs
  val () = s.tabs := TNil()
  val ph = s.tabs
  val ts2 = tabs_ins_buf(ts, idx, s.scratch, n)
  val () = tabs_sync_vfs(ts2, idx)
  val () = s.tabs := ts2
  val () = tabs_free(ph)
  val () = s.paste := Off
  val () = s.paste_plain := Off
in
end

fun on_sel(a: !App, p: !Plat, ev: &event): void =
  case+ a of
  | @APP(s) => let
      val k = event_of(ev_kind(ev))
      val nclip = buf_len(s.clip)
      val () = if is_ev(k, EvSelReq) then plat_reply_buf(p, ev, s.clip, nclip)
        else if is_ev(k, EvSelNotify) andalso is_on(s.paste) then on_sel_paste(s, p, ev)
        else ()
    in
      fold@(a)
    end

fun prepare_chrome(a: !App, f: !Font, r: !Rend): void =
  case+ a of
  | @APP(s) => let
      val () = load_font_if_needed(f, s)
      val () = ensure_chrome(f, r, s)
    in
      fold@(a)
    end

implement app_event(pf | a, p, f, r, ev, w, h) = let
  val () = prepare_chrome(a, f, r)
  val k = event_of(ev_kind(ev))
  (* a key or a click dismisses the notice line (a refused note) before it is handled *)
  val () = if is_ev(k, EvKey) orelse is_ev(k, EvDown) then app_notice_clear(a) else ()
in
  if is_ev(k, EvKey) then on_key(pf | a, p, f,r, ev)
  else if is_ev(k, EvDown) then on_down(pf | a, p, f, r, ev, w, h)
  else if is_ev(k, EvUp) then on_up(pf | a, f, r, ev, w)
  else if is_ev(k, EvMotion) then on_motion(a, f, r, ev, w)
  else if is_ev(k, EvWheel) then on_wheel(a, ev, h)
  else if is_ev(k, EvSelReq) orelse is_ev(k, EvSelNotify) then on_sel(a, p, ev)
  else ()
end
(* The first KImage node from i, or ~1; each step visits one of the n nodes. *)
fun find_img_run{n,t:nat}{i:nat | i <= n} .<n-i>. (doc: !DocOf(n, t), n: int(n), i: int(i)): int =
  if i >= n then ~1
  else if is_kind(doc_node_kind_at(doc, i), KImage) then i
  else find_img_run(doc, n, i + 1)

fun find_img{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), i: int): int =
  case+ node_ix(doc_node_count(doc), i) of
  | ~None_vt() => ~1
  | ~Some_vt(c) => find_img_run(doc, doc_node_count(doc), c)

(* The y and height of node ni, (~1, 0) when ni is not a node. *)
fun node_y_height{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), ni: int): @(int, int) =
  case+ node_ix(doc_node_count(doc), ni) of
  | ~None_vt() => @(~1, 0)
  | ~Some_vt(k) => @(doc_node_y_at(doc, k), doc_node_height_at(doc, k))

fun selftest_write_notes(pf: !Ingress | root: string): int = let
  val f1 = selftest_fixture_path(root, "a.md")
  val f2 = selftest_fixture_path(root, "b.md")
  var body = buf_make(32)
  val () = buffer_append_string(body, "anthracite bir\n")
  val w1 = app_write_text(pf | f1, body)
  val () = buffer_clear(body)
  val () = buffer_append_string(body, "anthracite iki\n")
  val w2 = app_write_text(pf | f2, body)
  val () = buf_free(f1)
  val () = buf_free(f2)
  val () = buf_free(body)
in
  (if ieq(w1, 1) andalso ieq(w2, 1) then 1 else 0)
end

fun selftest_search(pf: !Ingress | d1: !Buf): int = let
  var q = buf_make(16)
  val () = buffer_append_string(q, "anthracite")
  val writes_ok = selftest_write_notes(pf | buffer_c_string(d1))
  var hits = buf_make(64)
  var hmeta = buf_make(64)
  var hn: int = 0
  val () = refresh_search(d1, q, hits, hmeta, hn)
  val search_ok = if ige(hn, 2) andalso ieq(writes_ok, 1) then 1 else 0
  val () = buf_free(q)
  val () = buf_free(hits)
  val () = buf_free(hmeta)
in
  search_ok
end

fun selftest_img_resize(r: !Rend, root: string): int = let
  val f=font_open()
  val _ = workspace_font_start(f)
  var doc: Doc = doc_open()
  val s = "![[anth-t.png|68x90]]\n"
  val () = doc_insert(doc, c_str_ptr(s), c_strlen(s))
  var cache: Cache = CNil()
  var vault = buf_make(8)
  val () = buffer_append_string(vault, root)
  val _ = prepare_document_layout(f,doc, cache, r, vault, 18, 720, ViewEdit)
  val ()=font_free(f)
  val ii = find_img(doc, 0)
  val @(_, ih) = node_y_height(doc, ii)
  val ok = if ieq(ih, 90) then 1 else 0
  val () = doc_free(doc)
  val () = buf_free(vault)
  val () = cache_free(cache)
in
  ok
end

fun selftest_external_link(): int = let
  var doc: Doc = doc_open()
  val s = "Check [MathJax](https://www.mathjax.org/) here\n"
  val () = doc_insert(doc, c_str_ptr(s), c_strlen(s))
  val lnk = find_link(doc, 10, 0)
  var url = buf_make(16)
  val () = take_if(doc, lnk, url, toggle_of(ige(lnk, 0)))
  val ext = is_external_prefix(url)
  val ok = if ige(lnk, 0) andalso ext then 1 else 0
  val () = buf_free(url)
  val () = doc_free(doc)
in
  ok
end

fun selftest_quote_prefix(): int = let
  var doc: Doc = doc_open()
  val s = "> [!NOTE] Not\n"
  val () = doc_insert(doc, c_str_ptr(s), c_strlen(s))
  val pfx = line_quote_prefix(doc, 0, 13)
  val ok = if ieq(pfx, 2) then 1 else 0
  val () = doc_free(doc)
in
  ok
end
