(* Ingress, phase 2: window events. The raw event (win/win_events.sats) is read and
   decoded here, once; the shell receives a typed Event. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "win/event_words.sats"
staload "win/win_events.sats"
staload "win/system_news.sats"
staload "os/stop_signal.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
#include "ingress/ingress_door.hats"
staload "foundation/pixel.sats"

(* ---- Text filter ----------------------------------------------------------- *)

(* The buffer holds n raw bytes the window backend wrote (its logical length is not set),
   so the escape scan runs on the capacity-indexed view. *)
fun has_esc_run{m:nat | m <= SZ_MAX}{n,i:nat | n <= m; i <= n} .<n-i>. (
    b: !BufN(m),
    n: int(n),
    i: int(i)
): bool =
    if i >= n then
        false
    else if bufn_get(b, i) = CHAR_ESC then
        true
    else
        has_esc_run(b, n, i + 1)

(* Keep tab, newline and printable bytes of the first n bytes, in place. The read
   index r and the write index w <= r are static facts. *)
fun compact_loop{m:nat | m <= SZ_MAX}{n,r,w:nat | n <= m; w <= r; r <= n} .<n-r>. (
    b: !BufN(m),
    n: int(n),
    r: int(r),
    w: int(w)
): [w2:nat | w2 <= n] int(w2) =
    if r < n then let
        val byte = bufn_get(b, r)
        val keep =
            (byte >= CHAR_SPACE andalso byte <> CHAR_DEL)
                orelse byte = CHAR_TAB
                orelse byte = CHAR_LF
    in
        if keep then let
            val () = bufn_set(b, w, byte)
        in
            compact_loop(b, n, r + 1, w + 1)
        end else
            compact_loop(b, n, r + 1, w)
    end else
        w

implement ingress_filter_text(b, n) =
    if n >= 0 then (
        if has_esc_run(b, n, 0) then let
            val () = ingress_reject("x11.text", IngressMalformed(), "no_text")
        in
            0
        end else
            compact_loop(b, n, 0, 0)
    ) else let
        val why = (
            if n = ~1 then
                IngressOutOfRange()
            else
                IngressTooLarge()
        ): IngressError
        val () = ingress_reject("x11.text", why, "no_text")
    in
        0
    end

(* ---- Decoders --------------------------------------------------------------- *)

fun dropped(kind: string, e: IngressError): Event = let
    val () = ingress_reject(kind, e, "drop")
in
    EvRejected(e)
end

implement ingress_resize_of(w, h) =
    if w <= 0 then
        dropped("x11.resize", IngressOutOfRange())
    else if h > 0 then
        EvResize(w, h)
    else
        dropped("x11.resize", IngressOutOfRange())

fun press_button(press: Press, button: ButtonRead, x: Px, y: Px, mods: Mods): Event =
    case+ button of
    | ReadLeft() => EvButton(press, @{btn = BtnLeft, x = x, y = y, mods = mods})
    | ReadMiddle() => EvButton(press, @{btn = BtnMiddle, x = x, y = y, mods = mods})
    | ReadRight() => EvButton(press, @{btn = BtnRight, x = x, y = y, mods = mods})
    | ReadWheelUp() => dropped("x11.button", IngressOutOfRange())
    | ReadWheelDown() => dropped("x11.button", IngressOutOfRange())
    | ReadNoButton() => dropped("x11.button", IngressOutOfRange())

fun wheel_button(button: ButtonRead, x: Px, y: Px, mods: Mods): Event =
    case+ button of
    | ReadWheelUp() => EvWheel(@{btn = BtnWheelUp, x = x, y = y, mods = mods})
    | ReadWheelDown() => EvWheel(@{btn = BtnWheelDown, x = x, y = y, mods = mods})
    | ReadLeft() => dropped("x11.wheel", IngressOutOfRange())
    | ReadMiddle() => dropped("x11.wheel", IngressOutOfRange())
    | ReadRight() => dropped("x11.wheel", IngressOutOfRange())
    | ReadNoButton() => dropped("x11.wheel", IngressOutOfRange())

(* The pointer kinds ingress_pointer_of admits; its other kinds are malformed. *)
datatype PointerKind =
    | PointerDown
    | PointerUp
    | PointerWheel
    | PointerMotion

(* A point outside PX_MAX either side of the window is not one the window system reports. *)
fun placed(kind: PointerKind, button: ButtonRead, x: PxRead, y: PxRead, mods: Mods): Event =
    if x < ~PX_MAX_VALUE then
        dropped("x11.pointer", IngressOutOfRange())
    else if y >= ~PX_MAX_VALUE then (
        case+ kind of
        | PointerDown() => press_button(Pressed(), button, x, y, mods)
        | PointerUp() => press_button(Released(), button, x, y, mods)
        | PointerWheel() => wheel_button(button, x, y, mods)
        | PointerMotion() => EvMotion(@{x = x, y = y, mods = mods})
    ) else
        dropped("x11.pointer", IngressOutOfRange())

implement ingress_pointer_of(kind, button, x, y, mods) =
    case+ kind of
    | KindDown() => placed(PointerDown(), button, x, y, mods)
    | KindUp() => placed(PointerUp(), button, x, y, mods)
    | KindWheel() => placed(PointerWheel(), button, x, y, mods)
    | KindMotion() => placed(PointerMotion(), button, x, y, mods)
    | KindNone() => dropped("x11.pointer", IngressMalformed())
    | KindClose() => dropped("x11.pointer", IngressMalformed())
    | KindResize() => dropped("x11.pointer", IngressMalformed())
    | KindExpose() => dropped("x11.pointer", IngressMalformed())
    | KindKey() => dropped("x11.pointer", IngressMalformed())
    | KindSelReq() => dropped("x11.pointer", IngressMalformed())
    | KindSelNotify() => dropped("x11.pointer", IngressMalformed())
    | KindSelClear() => dropped("x11.pointer", IngressMalformed())
    | KindSystem() => dropped("x11.pointer", IngressMalformed())

(* The key's own control code (Escape types ESC) is not text: no rejection. The
   window backend wrote the bytes without setting the length, so the capacity view reads them. *)
fun lone_escape_in{m:nat | m <= SZ_MAX}(b: !BufN(m), n: TextCount(m)): bool =
    if n = 1 then bufn_get(b, 0) = CHAR_ESC else false

(* The text the key typed, n raw bytes the window backend wrote: none for the key's own control code,
   else what the text filter keeps. Its length is set while the buffer is indexed, so it is
   at most the capacity. *)
fun typed_text_in{m:nat | m <= SZ_MAX}(b: !BufN(m), n: TextCount(m)): [w:nat | w <= m] int(w) =
    if lone_escape_in(b, n) then
        0
    else
        ingress_filter_text(b, n)

fun typed_text{m:nat | m <= SZ_MAX}(b: !BufN(m), n: TextCount(m)): [w:nat | w <= m] int(w) = let
    val w = typed_text_in(b, n)
    val () = bufn_set_len(b, w)
in
    w
end

fun key_event{m:nat | m <= SZ_MAX}(k: KeyPress, b: BufN(m), n: Nat): Event =
    if n > 0 then
        EvText(k, b)
    else let
        val () = bufn_free(b)
    in
        EvKey(k)
    end

fun key_with{m:nat | m <= SZ_MAX}(
    key: KeyId,
    c: KeyCharRead,
    mods: Mods,
    text: BufN(m),
    n: TextCount(m)
): Event =
    if c >= 0 then let
        val w = typed_text(text, n)
        val k = KeyPressOf(key, (if c > 0 then Some_vt(c) else None_vt()): Option_vt(KeyChar), mods)
    in
        key_event(k, text, w)
    end else let
        val () = bufn_free(text)
    in
        dropped("x11.key_char", IngressOutOfRange())
    end

implement ingress_key_of(code, letter, mods, text, n) =
    if code >= 0 then
        key_with(code, letter, mods, text, n)
    else let
        val () = bufn_free(text)
    in
        dropped("x11.key", IngressOutOfRange())
    end

(* ---- The event -------------------------------------------------------------- *)

fun key_from(p: !Plat, ev: RawEvent): Event = let
    val @(text, n) = plat_key_text(p)
in
    ingress_key_of(ev.key, ev.letter, ev.mods, text, n)
end

(* The selection, whole: plat_read copies at most the capacity, which is above what one read of the
   window system can hold. *)
fun paste_from(p: !Plat): Event = let
    val b = bufn_make(INGRESS_PASTE_MAX_BYTES)
    val n = plat_read(p, b, INGRESS_PASTE_MAX_BYTES)
    val () = bufn_set_len(b, n)
in
    EvPaste(b)
end

fun pointer_from(ev: RawEvent, button: ButtonRead): Event =
    ingress_pointer_of(ev.kind, button, ev.x, ev.y, ev.mods)

fun decode(p: !Plat, ev: RawEvent): Event =
    case+ ev.kind of
    | KindNone() => EvNone()
    | KindClose() => EvClose()
    | KindExpose() => EvExpose()
    | KindResize() => ingress_resize_of(ev.x, ev.y)
    | KindKey() => key_from(p, ev)
    | KindDown() => pointer_from(ev, ev.button)
    | KindUp() => pointer_from(ev, ev.button)
    | KindWheel() => pointer_from(ev, ev.button)
    | KindMotion() => pointer_from(ev, ReadNoButton())
    | KindSelReq() => EvSelRequest(plat_request(p))
    | KindSelNotify() => paste_from(p)
    | KindSelClear() => EvSelLost()
    | KindSystem() => EvSystem(plat_news(p))

implement ingress_stop_watch(pf | ) = stop_signal_watch()

implement ingress_next_event(pf | p) =
    if stop_signal_came() then
        EvSignalExit()
    else
        decode(p, plat_next(p))

implement ingress_pending(pf | p) = plat_pending(p)

implement ingress_wait(pf | p, ms) = plat_wait(p, ms)

implement ingress_event_kind(ev) =
    case+ ev of
    | EvNone() => KindNone()
    | EvClose() => KindClose()
    | EvExpose() => KindExpose()
    | EvResize(_, _) => KindResize()
    | EvKey(_) => KindKey()
    | EvText(_, _) => KindKey()
    | EvButton(press, _) => (
            case+ press of
            | Pressed() => KindDown()
            | Released() => KindUp()
        )
    | EvMotion(_) => KindMotion()
    | EvWheel(_) => KindWheel()
    | EvSelRequest(_) => KindSelReq()
    | EvPaste(_) => KindSelNotify()
    | EvSelLost() => KindSelClear()
    | EvSystem(_) => KindSystem()
    | EvSignalExit() => KindNone()
    | EvRejected(_) => KindNone()

implement ingress_event_free(ev) =
    case+ ev of
    | ~EvNone() => ()
    | ~EvClose() => ()
    | ~EvExpose() => ()
    | ~EvResize(_, _) => ()
    | ~EvKey(k) => key_press_free(k)
    | ~EvText(k, b) => let
            val () = key_press_free(k)
        in
            bufn_free(b)
        end
    | ~EvButton(_, _) => ()
    | ~EvMotion(_) => ()
    | ~EvWheel(_) => ()
    | ~EvSelRequest(req) => plat_request_drop(req)
    | ~EvPaste(b) => bufn_free(b)
    | ~EvSelLost() => ()
    | ~EvSystem(news) => system_news_free(news)
    | ~EvSignalExit() => ()
    | ~EvRejected(_) => ()

implement ingress_answer_request(pf | p, req, data) = plat_reply(p, req, data)
