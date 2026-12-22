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
#include "ingress/ingress_door.hats"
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

(* How many of a buffer's m bytes the C side says it wrote, read once (text_count): a count in the
   buffer, TEXT_NEGATIVE, or TEXT_TOO_LARGE for one beyond it. *)
stadef TEXT_NEGATIVE = ~1
stadef TEXT_TOO_LARGE = ~2
typedef TextCount(m:int) = [n:int | TEXT_TOO_LARGE <= n; n <= m] int(n)

fun text_count{m:nat}(cap: int(m), n0: int): TextCount(m) = let
    val n = ingress_int(n0)
in
    if n < 0 then ~1 else if n <= cap then n else ~2
end

(* A rejected text (negative or beyond the capacity, or an escape byte) is logged
   and yields the empty result 0, never a clamped count. *)
fun compact_in{m:nat}(b: !BufN(m), n: TextCount(m)): [w:nat | w <= m] int(w) = let
    val cap = bufn_capacity(b)
in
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
end

implement ingress_filter_text(b, n) = let
    val () = buf_index_var(b)
    val count = text_count(bufn_capacity(b), n)
    val w = compact_in(b, count)
    val () = buf_unindex_var(b)
in
    w
end

(* ---- Decoders --------------------------------------------------------------- *)

(* The modifier masks of X are bits of the unsigned word it reports the held keys in. *)
fn mask_held(state: uint, mask: uint):<> bool = g0uint_land(state, mask) <> 0u

implement ingress_mods_of(state) = let
    val held = g0int2uint_int_uint(state)
in
    @{
        ctrl = mask_held(held, g0int2uint_int_uint(mod_ctrl())),
        shift = mask_held(held, g0int2uint_int_uint(mod_shift())),
        alt = mask_held(held, g0int2uint_int_uint(mod_alt()))
    }
end

fun dropped(kind: string, e: IngressError): Event = let
    val () = ingress_reject(kind, e, "drop")
in
    EvRejected(e)
end

(* The one parse of a screen coordinate the C side reports (a window size, a pointer point): a
   value within PX_MAX either side of the origin is a Px as it is; anything else is PX_REJECTED,
   below every Px, so each caller tests the result where it used to test the raw value. *)
stadef PX_REJECTED = ~16777217

typedef PxRead = [v:int | PX_REJECTED <= v; v <= PX_MAX] int(v)

fun px_gate(v0: int): PxRead = let
    val v = ingress_int(v0)
in
    if v < ~PX_MAX_VALUE then
        ~16777217
    else if v <= PX_MAX_VALUE then
        v
    else
        ~16777217
end

implement ingress_resize_of(w0, h0) = let
    val w = px_gate(w0)
    val h = px_gate(h0)
in
    if w <= 0 then
        dropped("x11.resize", IngressOutOfRange())
    else if h > 0 then
        EvResize(w, h)
    else
        dropped("x11.resize", IngressOutOfRange())
end

(* The buttons the C side reports, read once: 1-3 press and release, 4 and 5 turn the wheel. *)
datatype ButtonRead =
    | ReadLeft
    | ReadMiddle
    | ReadRight
    | ReadWheelUp
    | ReadWheelDown
    | ReadNoButton

fun button_read(button: int): ButtonRead =
    if button = 1 then
        ReadLeft()
    else if button = 2 then
        ReadMiddle()
    else if button = 3 then
        ReadRight()
    else if button = 4 then
        ReadWheelUp()
    else if button = 5 then
        ReadWheelDown()
    else
        ReadNoButton()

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

(* A point outside PX_MAX either side of the window is not one the X server reports. *)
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

implement ingress_pointer_of(kind, button0, x0, y0, state) = let
    val button = button_read(button0)
    val x = px_gate(x0)
    val y = px_gate(y0)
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
fun lone_escape_in{m:nat}(b: !BufN(m), n: TextCount(m)): bool =
    if n = 1 then bufn_get(b, 0) = CHAR_ESC else false

(* The text the key typed, n raw bytes the C side wrote: none for the key's own control code,
   else what the text filter keeps. Its length is set while the buffer is indexed, so it is
   at most the capacity. *)
fun typed_text_in{m:nat}(b: !BufN(m), n: TextCount(m)): [w:nat | w <= m] int(w) =
    if lone_escape_in(b, n) then
        0
    else
        compact_in(b, n)

fun typed_text{m:nat}(b: !BufN(m), n: TextCount(m)): [w:nat | w <= m] int(w) = let
    val w = typed_text_in(b, n)
    val () = bufn_set_len(b, w)
in
    w
end

fun key_event{m:nat}(k: KeyPress, b: BufN(m), n: Nat): Event =
    if n > 0 then
        EvText(k, b)
    else let
        val () = bufn_free(b)
    in
        EvKey(k)
    end

(* The letter of a key, read once: 0 when it has none, KEY_CHAR_REJECTED outside KeyChar. *)
stadef KEY_CHAR_REJECTED = ~1
typedef KeyCharRead = [c:int | KEY_CHAR_REJECTED <= c; c <= 122] int(c)

fun key_char_read(ch: int): KeyCharRead = let
    val c = ingress_int(ch)
in
    if c < 0 then ~1 else if c <= 122 then c else ~1
end

fun key_with{m:nat}(key: KeyId, c: KeyCharRead, mods: Mods, text: BufN(m), n: TextCount(m)): Event =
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

implement ingress_key_of(code, ch, state, text, n) = let
    val k = ingress_int(code)
    val b = buf_index_open(text)
    val count = text_count(bufn_capacity(b), n)
in
    if k >= 0 then (
        if k <= 283 then
            key_with(k, key_char_read(ch), ingress_mods_of(state), b, count)
        else let
            val () = bufn_free(b)
        in
            dropped("x11.key", IngressOutOfRange())
        end
    ) else let
        val () = bufn_free(b)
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
    case+ event_of(ev) of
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

implement ingress_answer_request(pf | p, req, data) = let
    val+ ~SelRequestOf(raw) = req
    var ev: event = raw
in
    plat_reply(p, ev, data)
end
