(* ---- Every event to what takes it ---------------------------------------------------- *)

(* What the keyboard on the screen did to the text it was shown; its Enter is the key. *)
fun on_field_edit(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    edit: FieldEdit,
    text: Buf
): void =
    case+ app_field_edit(pf | a, edit, text) of
    | EditDone() => ()
    | EditIsEnter() => let
            val mods = @{ctrl = false, shift = false, alt = false}: Mods
        in
            on_key_alone(pf | a, p, f, r, KeyPressOf(key_code(KeyReturn()), None_vt(), mods))
        end

fun on_system_news(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    news: SystemNews,
    w: PxPos,
    h: PxPos
): void =
    case+ news of
    | ~NewsEdit(edit, text) => on_field_edit(pf | a, p, f, r, edit, text)
    | ~NewsTouch(gesture) => on_gesture(pf | a, p, f, r, gesture, w, h)
    | ~NewsBack() => on_back(pf | a, p, f, r)
    | ~NewsNone() => ()
    | NewsRest() => app_system_news(pf | a, news)
    | NewsFront() => app_system_news(pf | a, news)
    | NewsFolder(_) => app_system_news(pf | a, news)

(* An event the preview's box did not take: a press or a key closes the box first, as the
   wheel off its box does. *)
fun app_event_route(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    ev: DeliveredEvent,
    w: PxPos,
    h: PxPos
): void = let
    val () =
        if is_press(ev) then
            app_link_peek_dismiss(a)
        else
            ()
in
    case+ ev of
    | ~EvKey(k) => on_key_alone(pf | a, p, f, r, k)
    | ~EvText(k, text) => on_key_text(pf | a, p, f, r, k, text)
    | ~EvButton(press, b) => on_button(pf | a, p, f, r, press, b, w, h)
    | ~EvMotion(m) => on_motion(pf | a, f, r, m, w)
    | ~EvWheel(b) =>
        if app_link_peek_wheel(a, b) then
            ()
        else
            app_wheel(pf | a, b, h)
    | ~EvSelRequest(req) => on_sel_request(pf | a, p, req)
    | ~EvPaste(b) => app_paste(pf | a, b)
    | ~EvNone() => ()
    | ~EvClose() => ()
    | ~EvExpose() => ()
    | ~EvResize(_, _) =>
        if plat_shows_field(p) then
            field_resized(a)
        else
            ()
    | ~EvSelLost() => ()
    | ~EvSystem(news) => on_system_news(pf | a, p, f, r, news, w, h)
    | ~EvSignalExit() => ()
end

implement app_event(pf | a, p, f, r, ev, w, h) = let
    val () = app_event_now(pf | a)
    val () = app_layout_fit(a, w)
    val () = prepare_chrome(pf | a, f, r)
    (* a key or a click dismisses the notice line (a refused note) before it is handled *)
    val () = if is_press(ev) then app_notice_clear(a) else ()
    (* the preview's box takes a press in it, a drag and a release begun there, Escape and the
       copy of its selection (link_peek_events.hats) *)
    val () = (
        case+ app_link_peek_take(pf | a, f, ev) of
        | PeekPassed() => app_event_route(pf | a, p, f, r, ev, w, h)
        | PeekTaken() => ingress_event_free(ev)
        | PeekCopied() => (ingress_event_free(ev); app_selection_apply(p, On, Off))
    )
in
    (* what the event asked of the renderer (a click on an embed asks for its source) is answered *)
    app_answer_renderer(pf | a)
end
