(* The seat of a Wayland client: its pointer and its keyboard (win_wl/wl_client.sats, win_wl/wl_steps.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "win/event_words.sats"
staload "win/input.sats"
staload "win/key_symbol.sats"
staload "win/keymap.sats"
staload "win/typing.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_requests.sats"
staload "win_wl/wl_scale.sats"
staload "win_wl/wl_steps.sats"
staload "win_wl/wl_wire.sats"
#include "foundation/doc_pixel_ops.hats"
#include "foundation/quotient.hats"

(* ---- The seat ---- *)

fn pointer_added{m:nat | m + 7 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    seat: Object(K_wl_seat)
):<!wrt> Written(m, 7) = let
    val pointer = object_new(r.table, IF_wl_pointer())
    val manager = r.ids.shape_manager
in
    if ~object_is(pointer) then
        m
    else let
        val () = r.ids.pointer := pointer
        val m2 = wl_seat_get_pointer(r.output, m, seat, pointer)
    in
        if object_is(manager) then let
            val device = object_new(r.table, IF_wp_cursor_shape_device_v1())
        in
            if object_is(device) then let
                val () = r.ids.shape_device := device
            in
                wp_cursor_shape_manager_v1_get_pointer(r.output, m2, manager, device, pointer)
            end else
                m2
        end else
            m2
    end
end

(* The event of a button of the program, or of the pointer alone, at its last place. *)
fn pointer_event(r: &Client, kind: EvKind, button: ButtonRead):<> ToldEvent =
    @{
        kind = kind,
        x = r.pointer.x,
        y = r.pointer.y,
        button = button,
        mods = modifiers_told(r.keyboard.state),
        key = 0,
        letter = 0
    }

fn is_down(r: &Client, button: ButtonRead):<> bool =
    case+ button of
    | ReadLeft() => r.pointer.left
    | ReadMiddle() => r.pointer.middle
    | ReadRight() => r.pointer.right
    | ReadWheelUp() => false
    | ReadWheelDown() => false
    | ReadNoButton() => false

fn down_set(r: &Client >> _, button: ButtonRead, down: bool):<!wrt> void =
    case+ button of
    | ReadLeft() => r.pointer.left := down
    | ReadMiddle() => r.pointer.middle := down
    | ReadRight() => r.pointer.right := down
    | ReadWheelUp() => ()
    | ReadWheelDown() => ()
    | ReadNoButton() => ()

(* The button goes up, if the program was told that it is down. *)
fn button_up{n:nat | n < EVENTS}(
    r: &Client >> _,
    n: int(n),
    button: ButtonRead
):<!wrt> [k:int | n <= k; k <= n + 1] int(k) =
    if is_down(r, button) then let
        val () = down_set(r, button, false)
        val raw = pointer_event(r, KindUp(), button)
    in
        event_put(r, n, raw, 0)
    end else
        n

(* The pointer left the window or is no more: whatever button the program saw go down goes up. *)
fn pointer_left{n:nat | n + 3 <= EVENTS}(
    r: &Client >> _,
    n: int(n)
):<!wrt> [k:int | n <= k; k <= n + 3] int(k) = let
    val () = r.pointer.inside := false
    val () = r.pointer.stepped := false
    val () = r.pointer.steps := 0
    val () = r.pointer.length := 0
    val () = r.pointer.wheel := 0
    val n = button_up(r, n, ReadLeft())
    val n = button_up(r, n, ReadMiddle())
in
    button_up(r, n, ReadRight())
end

fn pointer_dropped{m:nat | m + 4 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m)
):<!wrt> Written(m, 4) = let
    val device = r.ids.shape_device
    val pointer = r.ids.pointer
    val () = object_gone(r.table, device)
    val () = object_gone(r.table, pointer)
    val () = r.ids.shape_device := object_none(IF_wp_cursor_shape_device_v1())
    val () = r.ids.pointer := object_none(IF_wl_pointer())
    val m2 = (
        if object_is(device) then
            wp_cursor_shape_device_v1_destroy(r.output, m, device)
        else
            m
    ): Written(m, 2)
in
    if object_is(pointer) then
        wl_pointer_release(r.output, m2, pointer)
    else
        m2
end

(* The keys are as if none was held. *)
fn keyboard_left(r: &Client >> _):<!wrt> void = let
    val () = r.keyboard.repeating := false
in
    r.keyboard.state := 0
end

fn keyboard_dropped{m:nat | m + 2 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m)
):<!wrt> Written(m, 2) = let
    val keyboard = r.ids.keyboard
    val () = object_gone(r.table, keyboard)
    val () = r.ids.keyboard := object_none(IF_wl_keyboard())
    val () = keyboard_left(r)
in
    if object_is(keyboard) then
        wl_keyboard_release(r.output, m, keyboard)
    else
        m
end

fn keyboard_added{m:nat | m + 3 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    seat: Object(K_wl_seat)
):<!wrt> Written(m, 3) = let
    val keyboard = object_new(r.table, IF_wl_keyboard())
in
    if object_is(keyboard) then let
        val () = r.ids.keyboard := keyboard
    in
        wl_seat_get_keyboard(r.output, m, seat, keyboard)
    end else
        m
end

fn pointer_follows{n:events_before}{m:words_before}(
    r: &Client >> _,
    has: bool,
    seat: Object(K_wl_seat),
    n: int(n),
    m: int(m)
):<!wrt> [n2,m2:int | n <= n2; n2 <= n + 3; m <= m2; m2 <= m + 7] @(int(n2), int(m2)) = let
    val there = object_is(r.ids.pointer)
in
    if there = has then
        @(n, m)
    else if there then let
        val n2 = pointer_left(r, n)
        val m2 = pointer_dropped(r, m)
    in
        @(n2, m2)
    end else let
        val m2 = pointer_added(r, m, seat)
    in
        @(n, m2)
    end
end

fn keyboard_follows{m:nat | m + 3 <= OUTPUT_WORDS}(
    r: &Client >> _,
    has: bool,
    seat: Object(K_wl_seat),
    m: int(m)
):<!wrt> Written(m, 3) = let
    val there = object_is(r.ids.keyboard)
in
    if there = has then
        m
    else if there then
        keyboard_dropped(r, m)
    else
        keyboard_added(r, m, seat)
end

implement step_seat(r, message, n, m) = let
    val seat = r.ids.seat
in
    if message.event <> EV_wl_seat_capabilities then
        stepped(n, m)
    else if message.words < LEN_wl_seat_capabilities then
        malformed(r, n, m)
    else if object_is(seat) then let
        val has = word_in(r, message, AT_wl_seat_capabilities_capabilities)
        val pointer = word_has(has, EN_wl_seat_capability_pointer)
        val keyboard = word_has(has, EN_wl_seat_capability_keyboard)
        val @(n2, m2) = pointer_follows(r, pointer, seat, n, m)
        val m3 = keyboard_follows(r, keyboard, seat, m2)
    in
        stepped_to(n, m, n2, m3)
    end else
        stepped(n, m)
end

implement seat_gone(r, n, m) = let
    val seat = r.ids.seat
    val () = object_gone(r.table, seat)
    val () = r.ids.seat := object_none(IF_wl_seat())
    val () = r.seat_name := word_of(0)
    val n2 = pointer_left(r, n)
    val m2 = pointer_dropped(r, m)
    val m3 = keyboard_dropped(r, m2)
    val m4 = selections_gone(r, m3)
in
    if object_is(seat) then
        stepped_to(n, m, n2, wl_seat_release(r.output, m4, seat))
    else
        stepped_to(n, m, n2, m4)
end

(* ---- The pointer ---- *)

(* The pointer is at a place told in 256ths of a logical pixel. A place that is no coordinate is told as the
   window system told it, and is not where the pointer is taken to be. *)
fn pointer_moved{n:nat | n < EVENTS}(
    r: &Client >> _,
    n: int(n),
    place_x: Word,
    place_y: Word
):<!wrt> int(n + 1) = let
    val scale = r.window.next.scale
    val x = scaled_place(place_x, scale)
    val y = scaled_place(place_y, scale)
    val raw = @{
        kind = KindMotion(),
        x = x,
        y = y,
        button = ReadNoButton(),
        mods = modifiers_told(r.keyboard.state),
        key = 0,
        letter = 0
    }
    val () = (
        if x < arith_neg(PX_MAX_VALUE) then
            ()
        else if y < arith_neg(PX_MAX_VALUE) then
            ()
        else let
            val () = r.pointer.x := x
        in
            r.pointer.y := y
        end
    ): void
in
    event_put(r, n, raw, 0)
end

fn button_of(code: Word):<> ButtonRead =
    if word_is(code, BTN_LEFT) then
        ReadLeft()
    else if word_is(code, BTN_MIDDLE) then
        ReadMiddle()
    else if word_is(code, BTN_RIGHT) then
        ReadRight()
    else
        ReadNoButton()

fn is_button(button: ButtonRead):<> bool =
    case+ button of
    | ReadLeft() => true
    | ReadMiddle() => true
    | ReadRight() => true
    | ReadWheelUp() => false
    | ReadWheelDown() => false
    | ReadNoButton() => false

fn button_told{n:nat | n < EVENTS}(
    r: &Client >> _,
    n: int(n),
    button: ButtonRead,
    press: Press
):<!wrt> [k:int | n <= k; k <= n + 1] int(k) =
    if ~is_button(button) then
        n
    else
        case+ press of
        | Pressed() => let
                val () = down_set(r, button, true)
                val raw = pointer_event(r, KindDown(), button)
            in
                event_put(r, n, raw, 0)
            end
        | Released() => button_up(r, n, button)

fn press_of(state: Word):<> Press =
    if word_is(state, EN_wl_pointer_button_state_pressed) then
        Pressed()
    else
        Released()

fn wheel_held{v:int | ~1000000 <= v; v <= 1000000}(v: int(v)):<> WheelParts =
    if v > WHEEL_MAX then
        WHEEL_MAX
    else if v < ~WHEEL_MAX then
        ~WHEEL_MAX
    else
        v

(* Turned the other way, the wheel begins anew. *)
fn wheel_added(wheel: WheelParts, turned: WheelParts):<> WheelParts =
    if turned > 0 then (
        if wheel < 0 then
            turned
        else
            wheel_held(wheel + turned)
    ) else if turned < 0 then (
        if wheel > 0 then
            turned
        else
            wheel_held(wheel + turned)
    ) else
        wheel

fn frame_ended(r: &Client >> _):<!wrt> void = let
    val turned = (
        if r.pointer.stepped then
            r.pointer.steps
        else
            r.pointer.length
    ): WheelParts
    val () = r.pointer.wheel := wheel_added(r.pointer.wheel, turned)
    val () = r.pointer.stepped := false
    val () = r.pointer.steps := 0
in
    r.pointer.length := 0
end

fn steps_turned(r: &Client >> _, axis: Word, parts: WheelParts):<!wrt> void =
    if word_is(axis, EN_wl_pointer_axis_vertical_scroll) then let
        val () = r.pointer.stepped := true
    in
        r.pointer.steps := wheel_held(r.pointer.steps + parts)
    end else
        ()

implement step_pointer(r, message, n, m) =
    if message.event = EV_wl_pointer_motion then (
        if message.words >= LEN_wl_pointer_motion then let
            val x = word_in(r, message, AT_wl_pointer_motion_surface_x)
            val y = word_in(r, message, AT_wl_pointer_motion_surface_y)
            val n2 = pointer_moved(r, n, x, y)
        in
            stepped_to(n, m, n2, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_pointer_enter then (
        if message.words >= LEN_wl_pointer_enter then let
            val x = word_in(r, message, AT_wl_pointer_enter_surface_x)
            val y = word_in(r, message, AT_wl_pointer_enter_surface_y)
            val serial = word_in(r, message, AT_wl_pointer_enter_serial)
            val () = r.pointer.serial := serial
            val () = r.pointer.inside := true
            val n2 = pointer_moved(r, n, x, y)
            val m2 = cursor_set(r, m)
        in
            stepped_to(n, m, n2, m2)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_pointer_leave then let
        val n2 = pointer_left(r, n)
    in
        stepped_to(n, m, n2, m)
    end else if message.event = EV_wl_pointer_button then (
        if message.words >= LEN_wl_pointer_button then let
            val button = button_of(word_in(r, message, AT_wl_pointer_button_button))
            val state = word_in(r, message, AT_wl_pointer_button_state)
            val serial = word_in(r, message, AT_wl_pointer_button_serial)
            val () = serial_came(r, serial)
            val n2 = button_told(r, n, button, press_of(state))
        in
            stepped_to(n, m, n2, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_pointer_axis then (
        if message.words >= LEN_wl_pointer_axis then let
            val axis = word_in(r, message, AT_wl_pointer_axis_axis)
            val length = word_in(r, message, AT_wl_pointer_axis_value)
            val () = (
                if word_is(axis, EN_wl_pointer_axis_vertical_scroll) then
                    r.pointer.length :=
                        wheel_held(r.pointer.length + 3 * word_held(length, ~163840, 163840))
                else
                    ()
            ): void
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_pointer_axis_value120 then (
        if message.words >= LEN_wl_pointer_axis_value120 then let
            val axis = word_in(r, message, AT_wl_pointer_axis_value120_axis)
            val steps = word_in(r, message, AT_wl_pointer_axis_value120_value120)
            val () = steps_turned(r, axis, 64 * word_held(steps, ~7680, 7680))
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_pointer_axis_discrete then (
        if message.words >= LEN_wl_pointer_axis_discrete then let
            val axis = word_in(r, message, AT_wl_pointer_axis_discrete_axis)
            val turns = word_in(r, message, AT_wl_pointer_axis_discrete_discrete)
            val () = steps_turned(r, axis, 7680 * word_held(turns, ~64, 64))
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_pointer_frame then let
        val () = frame_ended(r)
    in
        stepped(n, m)
    end else
        stepped(n, m)

(* ---- The keyboard ---- *)

implement key_stroke(r, n, key) = let
    val state = r.keyboard.state
    val symbol = keymap_symbol(r.map, key, state, r.keyboard.layout)
    val @(step, typed) = typing_key(r.keyboard.typing, symbol, state, r.stroke)
in
    case+ step of
    | TypingHeld() => n
    | TypingDone() => let
            val () = bufn_copy(r.texts, KEY_TEXT_BYTES * n, r.stroke, 0, typed)
            val raw = @{
                kind = KindKey(),
                x = r.pointer.x,
                y = r.pointer.y,
                button = ReadNoButton(),
                mods = modifiers_told(state),
                key = symbol_key(symbol),
                letter = symbol_letter(symbol)
            }
        in
            event_put(r, n, raw, typed)
        end
end

(* A key that is held goes on typing, unless it is one like Shift; the key before it does not any more. *)
fn repeat_begun(r: &Client >> _, key: KeyCode, now: Instant):<!wrt> void =
    if r.keyboard.period = 0 then
        ()
    else if keymap_repeats(r.map, key) then let
        val () = r.keyboard.repeating := true
        val () = r.keyboard.key := key
        val delay = llint_mul(g1int2int_int_llint(r.keyboard.delay), 1000000LL)
    in
        r.keyboard.due := now + delay
    end else
        ()

fn repeat_ended(r: &Client >> _, key: KeyCode):<!wrt> void =
    if r.keyboard.key = key then
        r.keyboard.repeating := false
    else
        ()

(* The compositor counts the keys as the kernel does, a map from 8 more. *)
fn key_of(word: Word):<> [k:int | ~1 <= k; k < KEY_CODES] int(k) = let
    val key = word_count(word)
in
    if key < 1016 then key + 8 else ~1
end

fn key_told{n:events_before}{m:words_before}(
    r: &Client >> _,
    key: KeyCode,
    state: Word,
    n: int(n),
    m: int(m),
    now: Instant
):<!wrt> Progress(n, m) =
    if word_is(state, EN_wl_keyboard_key_state_pressed) then let
        val n2 = key_stroke(r, n, key)
        val () = repeat_begun(r, key, now)
    in
        stepped_to(n, m, n2, m)
    end else if word_is(state, EN_wl_keyboard_key_state_released) then let
        val () = repeat_ended(r, key)
    in
        stepped(n, m)
    end else
        stepped(n, m)

(* One modifier: held, counting for the next key, or locked. *)
fn modifier_on{b:pos | b <= 128}(
    held: Word,
    latched: Word,
    locked: Word,
    mask: int(b)
):<> [v:nat | v == 0 || v == b] int(v) =
    if word_has(held, mask) then
        mask
    else if word_has(latched, mask) then
        mask
    else if word_has(locked, mask) then
        mask
    else
        0

(* A map has names for the first eight bits alone. *)
fn modifiers_of(a: Word, b: Word, c: Word):<> ModifierState = let
    val low = modifier_on(a, b, c, 1) + modifier_on(a, b, c, 2)
    val mid = modifier_on(a, b, c, 4) + modifier_on(a, b, c, 8)
    val high = modifier_on(a, b, c, 16) + modifier_on(a, b, c, 32)
    val top = modifier_on(a, b, c, 64) + modifier_on(a, b, c, 128)
in
    low + mid + high + top
end

(* The milliseconds between two strokes of rate a second; none at a rate of 0. *)
fn period_of{t:nat | t <= 1000}(rate: int(t)):<> RepeatMs =
    if rate = 0 then
        0
    else let
        val ms = quotient(1000, rate)
    in
        if ms < 1 then 1 else ms
    end

implement step_keyboard(r, message, n, m, now) =
    if message.event = EV_wl_keyboard_key then (
        if message.words >= LEN_wl_keyboard_key then let
            val serial = word_in(r, message, AT_wl_keyboard_key_serial)
            val key = key_of(word_in(r, message, AT_wl_keyboard_key_key))
            val state = word_in(r, message, AT_wl_keyboard_key_state)
            val () = serial_came(r, serial)
        in
            if key >= 0 then
                key_told(r, key, state, n, m, now)
            else
                stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_keyboard_modifiers then (
        if message.words >= LEN_wl_keyboard_modifiers then let
            val held = word_in(r, message, AT_wl_keyboard_modifiers_mods_depressed)
            val latched = word_in(r, message, AT_wl_keyboard_modifiers_mods_latched)
            val locked = word_in(r, message, AT_wl_keyboard_modifiers_mods_locked)
            val layout = word_in(r, message, AT_wl_keyboard_modifiers_group)
            val () = r.keyboard.state := modifiers_of(held, latched, locked)
            val () = r.keyboard.layout := word_count(layout)
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_keyboard_keymap then (
        if message.words >= LEN_wl_keyboard_keymap then let
            val format = word_in(r, message, AT_wl_keyboard_keymap_format)
            val size = word_in(r, message, AT_wl_keyboard_keymap_size)
            val bytes = (
                if word_is(format, EN_wl_keyboard_keymap_format_xkb_v1) then
                    word_count(size)
                else
                    0
            ): Nat
            val () = r.file_bytes := bytes
        in
            stepped_for(n, m, StepKeymap())
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_keyboard_enter then (
        if message.words >= LEN_wl_keyboard_enter then let
            val serial = word_in(r, message, AT_wl_keyboard_enter_serial)
            val () = serial_came(r, serial)
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_keyboard_leave then let
        val () = keyboard_left(r)
    in
        stepped(n, m)
    end else if message.event = EV_wl_keyboard_repeat_info then (
        if message.words >= LEN_wl_keyboard_repeat_info then let
            val rate = word_in(r, message, AT_wl_keyboard_repeat_info_rate)
            val delay = word_in(r, message, AT_wl_keyboard_repeat_info_delay)
            val period = period_of(word_held(rate, 0, 1000))
            val () = r.keyboard.period := period
            val () = r.keyboard.delay := word_held(delay, 0, REPEAT_MS_MAX)
            val () =
                if period = 0 then
                    r.keyboard.repeating := false
                else
                    ()
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else
        stepped(n, m)
