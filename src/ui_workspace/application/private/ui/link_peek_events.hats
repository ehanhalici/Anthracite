(* ---- In the box: selecting, copying, following its links -------------------------------

   The box is a read-only view of the note it holds. A left press in it puts the held note's
   caret at the point (with shift it extends the selection; a second press at the same place
   within the double-click time selects the word there); a drag extends the selection, and past
   the box's top or bottom the note scrolls a wheel step each motion. While the press is held
   the box stays wherever the pointer goes; any press in the box keeps it. The copy key copies
   the selection as the editor copies (into the clip buffer, CLIPBOARD and PRIMARY owned). A
   release where the press was, on a link of the note, opens the link in the tab the box was
   shown from, as a click in reading mode does, and closes the box. Escape closes the box;
   other keys and a press outside close it as before (app_event). Nothing is typed into it. *)

(* What app_event does with an event the box saw: hands it on (Passed), drops it (Taken), or
   drops it and takes the X selections for the clip buffer just filled (Copied). *)
datatype PeekTake =
      PeekPassed
    | PeekTaken
    | PeekCopied

fun peek_gripped(p: LinkPeek): bool =
    case+ p.grip of
    | PeekGripFree() => false
    | PeekGripDown() => true
    | PeekGripDragged() => true

fun peek_grip_follows(p: LinkPeek): bool =
    case+ p.grip of
    | PeekGripDown() => true
    | PeekGripFree() => false
    | PeekGripDragged() => false

fun peek_on_open_box(s: &App_record, x: Px, y: Px): bool =
    peek_is_open(s.peek) andalso link_peek_screen(s) andalso peek_on_box(s.peek, x, y)

(* The held note's caret (or selection) moved to (x, y) as how says; its offset there. The
   box's text is at the document's size. *)
fun peek_select_at(f: !Font, s: &App_record >> _, x: Px, y: Px, how: PeekSelect): Nat = let
    val () = font_set_px(f, s.doc_fontpx)
    val at = link_peek_select(f, s.peek_note, s.peek.box, x, y, how, s.scratch)
    val () = font_set_px(f, s.fontpx)
in
    at
end

(* A press at the offset of the press before it, within its double-click time. *)
fun peek_double(s: &App_record, at: Nat): bool =
    click_in_time(s.peek.click_ns, s.now, s.run.double_click_ms) andalso at = s.peek.click_at

fun peek_press_how(b: Pointer): PeekSelect =
    if b.mods.shift then
        PeekSelectExtend
    else
        PeekSelectAt

(* A left press in the box: the caret, the extended selection or the word; the grip follows a
   link on release only for a plain single press. Other buttons only keep the box. *)
fun link_peek_press(f: !Font, s: &App_record >> _, b: Pointer): void = let
    val () = s.peek.state := PeekShown
in
    if is_btn(b.btn, BtnLeft) then let
        val how = peek_press_how(b)
        val at = peek_select_at(f, s, b.x, b.y, how)
        val double = not(b.mods.shift) andalso peek_double(s, at)
        val word =
            if double then
                peek_select_at(f, s, b.x, b.y, PeekSelectWord)
            else
                at
        val () = s.peek.click_at := word
    in
        if double then let
            val () = s.peek.grip := PeekGripDragged
        in
            s.peek.click_ns := 0LL
        end else let
            val () = s.peek.grip := (
                if b.mods.shift then
                    PeekGripDragged
                else
                    PeekGripDown
            )
        in
            s.peek.click_ns := s.now
        end
    end else
        ()
end

(* A drag past the box's top or bottom scrolls the note a wheel step toward it. *)
fun peek_drag_scroll(s: &App_record >> _, y: Px): void =
    if y < s.peek.box.y then
        link_peek_scroll(s.peek_note, PeekWayUp, s.run.wheel_px)
    else if y >= arith_add(s.peek.box.y, s.peek.box.h) then
        link_peek_scroll(s.peek_note, PeekWayDown, s.run.wheel_px)
    else
        ()

(* A motion while the press is held: the selection reaches the point; once it leaves the
   pressed offset the release follows no link. *)
fun link_peek_drag(f: !Font, s: &App_record >> _, x: Px, y: Px): void = let
    val () = s.peek.last_x := x
    val () = s.peek.last_y := y
    val () = peek_drag_scroll(s, y)
    val at = peek_select_at(f, s, x, y, PeekSelectExtend)
in
    if at <> s.peek.click_at then
        s.peek.grip := PeekGripDragged
    else
        ()
end

(* The link the box followed: a note of the vault opens in the box's tab (its anchor jumped
   to), an outside address goes to the browser, one a cut search did not find is told in the notice
   line; each way the box closes. *)
fun link_peek_go(
    pf: !Ingress | s: &App_record >> _,
    kind: EmbedNavigationKind,
    path: Buf,
    anchor: &Buf >> _
): void =
    case+ kind of
    | EmbedNavigationNone() => buf_free(path)
    | EmbedNavigationUntold() => let
            val () = notice_link_untold(s.notice, path)
            val () = buf_free(path)
        in
            link_peek_dismiss(s)
        end
    | EmbedNavigationExternal() => let
            val () = ingress_open_url(pf | buf_cstr(path))
            val () = buf_free(path)
        in
            link_peek_dismiss(s)
        end
    | EmbedNavigationFile() => let
            val tab = s.peek.tab
            val () = link_peek_dismiss(s)
            (* the tab the note opens in; wiki_open_in_place says the one it showed *)
            var target: TabIx = tab
            val ts0 = s.tabs
            val () = s.tabs := TNil()
            val length = buf_len(anchor)
            val ts1 = wiki_open_in_place(pf | s, ts0, tab, anchor, path, length, target)
            val ph = s.tabs
            val () = s.tabs := ts1
            val () = pending_work_publish(tabs_free(ph))
            val count = tabs_len(s.tabs)
            val () =
                if target >= 0 then
                    editor_wiki_focus_act(s, count, target)
                else
                    ()
        in
            save_app_session(pf | s)
        end

fun peek_link_kind(
    f: !Font,
    s: &App_record >> _,
    x: Px,
    y: Px,
    path: &Buf >> _,
    anchor: &Buf >> _
): EmbedNavigationKind =
    link_peek_link(f, s.peek_note, s.peek.box, x, y, s.vault, s.cache, s.scratch, path, anchor)

fun peek_link_goes(kind: EmbedNavigationKind): bool =
    case+ kind of
    | EmbedNavigationNone() => false
    | EmbedNavigationFile() => true
    | EmbedNavigationExternal() => true
    | EmbedNavigationUntold() => true

(* The link of the held note under (x, y), its target resolved through the frame's memo (a
   resolution not answered yet is answered and the link asked once more), followed. False when
   the point is on no link that leads anywhere or is told of. *)
fun link_peek_follow(pf: !Ingress | f: !Font, s: &App_record >> _, x: Px, y: Px): bool = let
    var path: Buf = buf_make(0)
    var anchor: Buf = buf_make(0)
    val () = font_set_px(f, s.doc_fontpx)
    val first = peek_link_kind(f, s, x, y, path, anchor)
    val kind: EmbedNavigationKind =
        if render_settle(pf | s.cache) then
            peek_link_kind(f, s, x, y, path, anchor)
        else
            first
    val () = font_set_px(f, s.fontpx)
    val goes = peek_link_goes(kind)
    val () = link_peek_go(pf | s, kind, path, anchor)
    val () = buf_free(anchor)
in
    goes
end

(* The release of a press held in the box: a single press that did not move follows the link
   there; otherwise the box stays while the pointer is on it or its link, else it closes
   PEEK_DELAY_MS later. *)
fun link_peek_let_go(pf: !Ingress | f: !Font, s: &App_record >> _, x: Px, y: Px): void = let
    val follows = peek_grip_follows(s.peek)
    val () = s.peek.grip := PeekGripFree
in
    if follows andalso link_peek_follow(pf | f, s, x, y) then
        ()
    else
        link_peek_motion_open(s, x, y)
end

(* The key is the copy command of the keymap (the chord state of the editor is not touched). *)
fun peek_key_copies(s: &App_record, k: !KeyPress): bool = let
    var chord: Toggle = Off
    var chord_mods: KmMods = 0
    var chord_key: KmKey = 0
    val cmd = keymap_resolve(
        s.keymap,
        chord,
        chord_mods,
        chord_key,
        keymap_event_mods(key_press_mods(k)),
        key_press_key(k),
        On
    )
in
    is_cmd(cmd, CMD_COPY)
end

(* A key while the box is open: Escape closes it, the copy key copies its selection; any other
   key goes on (and closes the box, app_event). *)
fun link_peek_key(s: &App_record >> _, k: !KeyPress): PeekTake =
    if not(peek_is_open(s.peek)) then
        PeekPassed
    else if key_press_is(k, KeyEscape) then let
        val () = link_peek_dismiss(s)
    in
        PeekTaken
    end else if is_off(s.chord_active)
        andalso link_peek_selected(s.peek_note)
        andalso peek_key_copies(s, k)
    then
        if link_peek_copy(s.peek_note, s.clip) then
            PeekCopied
        else
            PeekTaken
    else
        PeekPassed

fun link_peek_button(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    press: Press,
    b: Pointer
): PeekTake =
    case+ press of
    | Pressed() =>
        if peek_on_open_box(s, b.x, b.y) then let
            val () = link_peek_press(f, s, b)
        in
            PeekTaken
        end else
            PeekPassed
    | Released() =>
        if peek_gripped(s.peek) then let
            val () = link_peek_let_go(pf | f, s, b.x, b.y)
        in
            PeekTaken
        end else
            PeekPassed

fun link_peek_event(pf: !Ingress | s: &App_record >> _, f: !Font, ev: !DeliveredEvent): PeekTake =
    case+ ev of
    | EvButton(press, b) => link_peek_button(pf | s, f, press, b)
    | EvMotion(m) =>
        if peek_gripped(s.peek) then let
            val () = link_peek_drag(f, s, m.x, m.y)
        in
            PeekTaken
        end else
            PeekPassed
    | EvKey(k) => link_peek_key(s, k)
    | EvText(k, _) => link_peek_key(s, k)
    | EvNone() => PeekPassed
    | EvClose() => PeekPassed
    | EvExpose() => PeekPassed
    | EvResize(_, _) => PeekPassed
    | EvWheel(_) => PeekPassed
    | EvSelRequest(_) => PeekPassed
    | EvPaste(_) => PeekPassed
    | EvSelLost() => PeekPassed
    | EvSystem(_) => PeekPassed
    | EvSignalExit() => PeekPassed

(* The box's part of an event (app_event), before the event goes anywhere else. *)
fun app_link_peek_take(pf: !Ingress | a: !App, f: !Font, ev: !DeliveredEvent): PeekTake =
    case+ a of
    | @APP(s) => let
            val take = link_peek_event(pf | s, f, ev)
        in
            fold@(a);
            take
        end
