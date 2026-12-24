#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "win/input.sats"
staload "win/event_words.sats"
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

implement x11_mods_of(state) =
    @{
        ctrl = mask_held(state, ControlMask),
        shift = mask_held(state, ShiftMask),
        alt = mask_held(state, Mod1Mask)
    }

implement x11_text_count(n) =
    if n < 0 then
        0
    else if n < KEY_TEXT_BYTES then
        n
    else
        0

(* A symbol as an int; ~1 for one beyond an int, which X gives to no key. *)
fn symbol_word(symbol: ulint):<> [k:int | k >= ~1] int(k) =
    if symbol <= 0x7FFFFFFFUL then let
        val k = int_word(g0uint2int_uint_int(g0uint2uint_ulint_uint(symbol)))
    in
        if k >= 0 then k else ~1
    end else
        ~1

(* The symbols of the printable ASCII characters are the characters. *)
fn lower_case{c:nat | c <= 126}(c: int(c)):<> [r:nat | r <= 126] int(r) =
    if c < CHAR_UPPER_A then
        c
    else if c <= CHAR_UPPER_Z then
        c + 32
    else
        c

implement x11_letter_of(symbol) = let
    val k = symbol_word(symbol)
in
    if k < CHAR_ZERO then
        0
    else if k <= CHAR_NINE then
        k
    else if k < CHAR_UPPER_A then
        0
    else if k <= CHAR_UPPER_Z then
        k + 32
    else if k < CHAR_LOWER_A then
        0
    else if k <= CHAR_LOWER_Z then
        k
    else
        0
end

(* The KeyId of F1 is 272, and the others follow it (win/input.sats, KeyId). *)
fn function_key{k:int}(k: int(k)):<> KeyId =
    if k = XK_F1 then
        272
    else if k = XK_F2 then
        273
    else if k = XK_F3 then
        274
    else if k = XK_F4 then
        275
    else if k = XK_F5 then
        276
    else if k = XK_F6 then
        277
    else if k = XK_F7 then
        278
    else if k = XK_F8 then
        279
    else if k = XK_F9 then
        280
    else if k = XK_F10 then
        281
    else if k = XK_F11 then
        282
    else if k = XK_F12 then
        283
    else
        0

(* A key with a name, on the main part of the keyboard or on its number pad. *)
fn named_key{k:int}(k: int(k)):<> KeyId =
    if k = XK_Left orelse k = XK_KP_Left then
        key_code(KeyLeft())
    else if k = XK_Right orelse k = XK_KP_Right then
        key_code(KeyRight())
    else if k = XK_Up orelse k = XK_KP_Up then
        key_code(KeyUp())
    else if k = XK_Down orelse k = XK_KP_Down then
        key_code(KeyDown())
    else if k = XK_BackSpace then
        key_code(KeyBackspace())
    else if k = XK_Delete orelse k = XK_KP_Delete then
        key_code(KeyDelete())
    else if k = XK_Home orelse k = XK_KP_Home then
        key_code(KeyHome())
    else if k = XK_End orelse k = XK_KP_End then
        key_code(KeyEnd())
    else if k = XK_Return orelse k = XK_KP_Enter then
        key_code(KeyReturn())
    else if k = XK_Tab orelse k = XK_KP_Tab orelse k = XK_ISO_Left_Tab then
        key_code(KeyTab())
    else if k = XK_Escape then
        key_code(KeyEscape())
    else if k = XK_Page_Up orelse k = XK_KP_Page_Up then
        key_code(KeyPageUp())
    else if k = XK_Page_Down orelse k = XK_KP_Page_Down then
        key_code(KeyPageDown())
    else
        function_key(k)

implement x11_key_of(symbol) = let
    val k = symbol_word(symbol)
in
    if k < CHAR_SPACE then
        0
    else if k <= CHAR_TILDE then
        lower_case(k)
    else
        named_key(k)
end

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
