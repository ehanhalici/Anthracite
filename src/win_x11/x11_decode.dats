#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/key_symbol.sats"
staload "win/win_events.sats"
staload "win_x11/x11.sats"
staload "win_x11/x11_decode.sats"
#include "foundation/checked_ix.hats"

implement x11_event_of(kind) =
    if kind = KeyPress then
        EventKeyPress()
    else if kind = MotionNotify then
        EventMotion()
    else if kind = ButtonPress then
        EventButtonPress()
    else if kind = ButtonRelease then
        EventButtonRelease()
    else if kind = ConfigureNotify then
        EventConfigure()
    else if kind = Expose then
        EventExpose()
    else if kind = ClientMessage then
        EventClient()
    else if kind = SelectionRequest then
        EventSelectionRequest()
    else if kind = SelectionNotify then
        EventSelectionNotify()
    else if kind = SelectionClear then
        EventSelectionClear()
    else
        EventOther()

(* ---- The words ---- *)

fn mask_held(state: uint, mask: uint):<> bool = g0uint_land(state, mask) <> 0u

(* X numbers the modifiers as win/key_symbol.sats does; the program asks for three of them. *)
fn state_told(state: uint):<> ModifierState = let
    val shift = (if mask_held(state, ShiftMask) then 1 else 0): natLte(1)
    val control = (if mask_held(state, ControlMask) then 4 else 0): natLte(4)
    val alt = (if mask_held(state, Mod1Mask) then 8 else 0): natLte(8)
in
    shift + control + alt
end

implement x11_mods_of(state) = modifiers_told(state_told(state))

implement x11_text_count(n) =
    if n < 0 then
        0
    else if n < KEY_TEXT_BYTES then
        n
    else
        0

(* A symbol as an int; 0, which is none, for one beyond an int: X gives such to no key. *)
fn symbol_told(symbol: ulint):<> KeySymbol =
    if symbol <= 0x7FFFFFFFUL then let
        val k = int_word(g0uint2int_uint_int(g0uint2uint_ulint_uint(symbol)))
    in
        if k >= 0 then k else 0
    end else
        0

implement x11_letter_of(symbol) = symbol_letter(symbol_told(symbol))

implement x11_key_of(symbol) = symbol_key(symbol_told(symbol))

(* ---- The events ---- *)

fn no_mods():<> Mods = @{ctrl = false, shift = false, alt = false}

(* An event of the kind and nothing else to it. *)
fn bare(kind: EvKind):<> RawEvent =
    @{kind = kind, x = 0, y = 0, button = ReadNoButton(), mods = no_mods(), key = 0, letter = 0}

fn button_event{x,y:int}(
    kind: EvKind,
    x: int(x),
    y: int(y),
    state: uint,
    button: uint
):<> RawEvent =
    @{
        kind = kind,
        x = event_px_read(x),
        y = event_px_read(y),
        button = event_button_read(int_word(g0uint2int_uint_int(button))),
        mods = x11_mods_of(state),
        key = 0,
        letter = 0
    }

implement x11_nothing() = bare(KindNone())

implement x11_key(x, y, state, symbol) =
    @{
        kind = KindKey(),
        x = event_px_read(x),
        y = event_px_read(y),
        button = ReadNoButton(),
        mods = x11_mods_of(state),
        key = x11_key_of(symbol),
        letter = x11_letter_of(symbol)
    }

implement x11_press(x, y, state, button) =
    if button < Button4 then
        button_event(KindDown(), x, y, state, button)
    else if button <= Button5 then
        button_event(KindWheel(), x, y, state, button)
    else
        x11_nothing()

implement x11_release(x, y, state, button) =
    if button < Button4 then
        button_event(KindUp(), x, y, state, button)
    else
        x11_nothing()

implement x11_motion(x, y, state) = button_event(KindMotion(), x, y, state, 0u)

implement x11_resize(w, h) =
    @{
        kind = KindResize(),
        x = event_px_read(w),
        y = event_px_read(h),
        button = ReadNoButton(),
        mods = no_mods(),
        key = 0,
        letter = 0
    }

implement x11_expose(left) =
    if left = 0 then
        bare(KindExpose())
    else
        x11_nothing()

implement x11_client(word, delete_window) =
    if word = delete_window then
        bare(KindClose())
    else
        x11_nothing()

implement x11_selection_asked() = bare(KindSelReq())

implement x11_selection_told() = bare(KindSelNotify())

implement x11_selection_lost() = bare(KindSelClear())
