(* Ingress, phase 2: X11 events. The raw event (core_platform/x11.sats) is read and
   decoded here, once; the shell receives a typed Event. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "core_platform/input.sats"
staload "core_platform/x11.sats"
staload "core_platform/platform.sats"
staload "core_platform/x11_events.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "foundation/pixel.sats"

(* ---- Text filter ----------------------------------------------------------- *)

(* The buffer holds n raw bytes the C side wrote (its logical length is not set),
   so the escape scan runs on the capacity-indexed view. *)
fun has_esc_run{m:nat | m <= SZ_MAX}{n,i:nat | n <= m; i <= n} .<n-i>. (
    b: !BufN(m),
    n: int(n),
    i: int(i)
): bool =
    if i >= n then
        false
    else if ieq(bufn_get(b, i), CHAR_ESC) then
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
            (ige(byte, CHAR_SPACE) andalso ine(byte, CHAR_DEL))
                orelse ieq(byte, CHAR_TAB)
                orelse ieq(byte, CHAR_LF)
    in
        if keep then let
            val () = bufn_set(b, w, byte)
        in
            compact_loop(b, n, r + 1, w + 1)
        end else
            compact_loop(b, n, r + 1, w)
    end else
        w

(* A rejected text (negative or beyond the capacity, or an escape byte) is logged
   and yields the empty result 0, never a clamped count. *)
fun compact_in{m:nat}(b: !BufN(m), n0: int): [w:nat | w <= m] int(w) = let
    val n = airlock_int(n0)
    val cap = bufn_capacity(b)
in
    if n >= 0 then (
        if n <= cap then (
            if has_esc_run(b, n, 0) then let
                val () = ingress_reject("x11.text", IngressMalformed(), "no_text")
            in
                0
            end else
                compact_loop(b, n, 0, 0)
        ) else let
            val () = ingress_reject("x11.text", IngressTooLarge(), "no_text")
        in
            0
        end
    ) else let
        val () = ingress_reject("x11.text", IngressOutOfRange(), "no_text")
    in
        0
    end
end

implement ingress_filter_text(b, n) = let
    val () = buf_index_var(b)
    val w = compact_in(b, n)
    val () = buf_unindex_var(b)
in
    w
end

(* ---- Decoders --------------------------------------------------------------- *)

implement ingress_mods_of(state) =
    @{
        ctrl = anth_iand(state, mod_ctrl()) <> 0,
        shift = anth_iand(state, mod_shift()) <> 0,
        alt = anth_iand(state, mod_alt()) <> 0
    }

fun dropped(kind: string, e: IngressError): Event = let
    val () = ingress_reject(kind, e, "drop")
in
    EvRejected(e)
end

(* The one parse of a screen coordinate the C side reports (a window size, a pointer point): a
   value within PX_MAX either side of the origin is a Px as it is; anything else is PX_REJECTED,
   below every Px, so each caller tests the result where it used to test the raw value. *)
stadef PX_REJECTED = ~16777217

fun px_gate(v0: int): [v:int | PX_REJECTED <= v; v <= PX_MAX] int(v) = let
    val v = airlock_int(v0)
in
    if v >= PX_MIN_VALUE then
        (if v <= PX_MAX_VALUE then v else ~16777217)
    else
        ~16777217
end

implement ingress_resize_of(w0, h0) = let
    val w = px_gate(w0)
    val h = px_gate(h0)
in
    if w > 0 then (
        if h > 0 then
            EvResize(w, h)
        else
            dropped("x11.resize", IngressOutOfRange())
    ) else
        dropped("x11.resize", IngressOutOfRange())
end

(* Buttons 1-3 press and release; anything else is not a button the C side reports. *)
fun press_button(press: Press, button: int, x: Px, y: Px, mods: Mods): Event =
    if ieq(button, 1) then
        EvButton(press, @{btn = BtnLeft, x = x, y = y, mods = mods})
    else if ieq(button, 2) then
        EvButton(press, @{btn = BtnMiddle, x = x, y = y, mods = mods})
    else if ieq(button, 3) then
        EvButton(press, @{btn = BtnRight, x = x, y = y, mods = mods})
    else
        dropped("x11.button", IngressOutOfRange())

fun wheel_button(button: int, x: Px, y: Px, mods: Mods): Event =
    if ieq(button, 4) then
        EvWheel(@{btn = BtnWheelUp, x = x, y = y, mods = mods})
    else if ieq(button, 5) then
        EvWheel(@{btn = BtnWheelDown, x = x, y = y, mods = mods})
    else
        dropped("x11.wheel", IngressOutOfRange())

(* The pointer kinds ingress_pointer_of admits; its other kinds are malformed. *)
datatype PointerKind =
    | PointerDown
    | PointerUp
    | PointerWheel
    | PointerMotion

(* A point outside PX_MAX either side of the window is not one the X server reports. *)
fun placed(kind: PointerKind, button: int, x0: int, y0: int, mods: Mods): Event = let
    val x = px_gate(x0)
    val y = px_gate(y0)
in
    if x >= PX_MIN_VALUE then (
        if y >= PX_MIN_VALUE then (
            case+ kind of
            | PointerDown() => press_button(Pressed(), button, x, y, mods)
            | PointerUp() => press_button(Released(), button, x, y, mods)
            | PointerWheel() => wheel_button(button, x, y, mods)
            | PointerMotion() => EvMotion(@{x = x, y = y, mods = mods})
        ) else
            dropped("x11.pointer", IngressOutOfRange())
    ) else
        dropped("x11.pointer", IngressOutOfRange())
end

implement ingress_pointer_of(kind, button, x, y, state) = let
    val mods = ingress_mods_of(state)
in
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
end

(* The key's own control code (Escape types ESC) is not text: no rejection. The C
   side wrote the bytes without setting the length, so the capacity view reads them. *)
fun lone_escape_in{m:nat}(b: !BufN(m), n: int): bool = let
    val cap = bufn_capacity(b)
in
    if ieq(n, 1) then (
        if cap > 0 then
            ieq(bufn_get(b, 0), CHAR_ESC)
        else
            false
    ) else
        false
end

fun lone_escape(b: &Buf >> _, n: int): bool = let
    val () = buf_index_var(b)
    val r = lone_escape_in(b, n)
    val () = buf_unindex_var(b)
in
    r
end

fun typed_text(b: &Buf >> _, n: int): [w:nat] int(w) =
    if lone_escape(b, n) then
        0
    else
        ingress_filter_text(b, n)

fun key_event(k: KeyPress, b: Buf, n: int): Event =
    if n > 0 then let
        val ok = buf_set_len_checked(b, n)
    in
        if ok then
            EvText(k, buf_index_open(b))
        else let
            val () = buf_free(b)
            val () = key_press_free(k)
        in
            dropped("x11.text", IngressTooLarge())
        end
    end else let
        val () = buf_free(b)
    in
        EvKey(k)
    end

fun key_with(key: KeyId, ch: int, mods: Mods, text: Buf, n: int): Event = let
    val [c:int] c = airlock_int(ch)
in
    if c >= 0 then (
        if c <= 122 then let
            var b = text
            val w = typed_text(b, n)
            val k =
                KeyPressOf(key, (if c > 0 then Some_vt(c) else None_vt()): Option_vt(KeyChar), mods)
        in
            key_event(k, b, w)
        end else let
            val () = buf_free(text)
        in
            dropped("x11.key_char", IngressOutOfRange())
        end
    ) else let
        val () = buf_free(text)
    in
        dropped("x11.key_char", IngressOutOfRange())
    end
end

implement ingress_key_of(code, ch, state, text, n) = let
    val k = airlock_int(code)
in
    if k >= 0 then (
        if k <= 283 then
            key_with(k, ch, ingress_mods_of(state), text, n)
        else let
            val () = buf_free(text)
        in
            dropped("x11.key", IngressOutOfRange())
        end
    ) else let
        val () = buf_free(text)
    in
        dropped("x11.key", IngressOutOfRange())
    end
end

(* ---- The event -------------------------------------------------------------- *)

#define KEY_TEXT_BYTES 64

fun key_from(ev: &event): Event = let
    var b = buf_make(KEY_TEXT_BYTES)
    val n = ev_text(ev, buf_ptr(b), buf_cap(b))
in
    ingress_key_of(ev_keysym(ev), ev_key_char(ev), ev_mods(ev), b, n)
end

(* The selection property, whole: plat_read copies at most the capacity, which is
   above what one read of the X server can hold. *)
fun paste_from(p: !Plat, ev: &event): Event = let
    val b = bufn_make(INGRESS_PASTE_MAX_BYTES)
    val n = plat_read(p, ev, bufn_ptr(b), INGRESS_PASTE_MAX_BYTES)
    val () = bufn_set_len(b, n)
in
    EvPaste(b)
end

fun decode(p: !Plat, ev: &event): Event =
    case+ event_of(ev_kind(ev)) of
    | KindNone() => EvNone()
    | KindClose() => EvClose()
    | KindExpose() => EvExpose()
    | KindResize() => ingress_resize_of(ev_w(ev), ev_h(ev))
    | KindKey() => key_from(ev)
    | KindDown() => ingress_pointer_of(KindDown(), ev_button(ev), ev_x(ev), ev_y(ev), ev_mods(ev))
    | KindUp() => ingress_pointer_of(KindUp(), ev_button(ev), ev_x(ev), ev_y(ev), ev_mods(ev))
    | KindWheel() => ingress_pointer_of(KindWheel(), ev_button(ev), ev_x(ev), ev_y(ev), ev_mods(ev))
    | KindMotion() => ingress_pointer_of(KindMotion(), 0, ev_x(ev), ev_y(ev), ev_mods(ev))
    | KindSelReq() => EvSelRequest(SelRequestOf(ev))
    | KindSelNotify() => paste_from(p, ev)
    | KindSelClear() => EvSelLost()

implement ingress_next_event(pf | p) =
    if x_sig_exit() = 1 then
        EvSignalExit()
    else let
        var ev: event
        val () = plat_next(p, ev)
    in
        decode(p, ev)
    end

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
    | ~EvSelRequest(req) => let
            val+ ~SelRequestOf(_) = req
        in
            ()
        end
    | ~EvPaste(b) => bufn_free(b)
    | ~EvSelLost() => ()
    | ~EvSignalExit() => ()
    | ~EvRejected(_) => ()

implement ingress_answer_request(pf | p, req, data, n) = let
    val+ ~SelRequestOf(raw) = req
    var ev: event = raw
in
    plat_reply(p, ev, buf_ptr(data), n)
end
