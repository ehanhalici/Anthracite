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
staload "win_win32/event_ring.sats"
staload "win_win32/w32_message.sats"
staload "win_win32/w32_keys.sats"
staload "win_win32/w32_numbers.sats"

(* ---- What is held ---- *)

fn is_altgr(held: HeldKeys):<> bool = held.right_alt andalso held.left_control

implement mods_of(held) = let
    val altgr = is_altgr(held)
in
    @{
        ctrl = held.right_control orelse (held.left_control andalso not(altgr)),
        shift = held.shift,
        alt = held.left_alt orelse (held.right_alt andalso not(altgr))
    }
end

implement mods_before(held, key) = let
    val mods = mods_of(held)
in
    @{
        ctrl = mods.ctrl andalso key <> VK_CONTROL,
        shift = mods.shift andalso key <> VK_SHIFT,
        alt = mods.alt andalso key <> VK_MENU
    }
end

(* ---- Which key it is ---- *)

implement is_modifier(key) =
    (VK_SHIFT <= key andalso key <= VK_MENU)
        orelse (VK_LSHIFT <= key andalso key <= VK_RMENU)
        orelse key = VK_CAPITAL
        orelse key = VK_NUMLOCK
        orelse key = VK_SCROLL
        orelse key = VK_LWIN
        orelse key = VK_RWIN

implement is_for_system(key) = key = VK_F4 orelse key = VK_SPACE

implement is_taken(key) = key = VK_PROCESSKEY

(* The digits and the signs of the number pad, which X11 has symbols of their own for. *)
fn is_of_pad(key: VirtualKey):<> bool = VK_NUMPAD0 <= key andalso key <= VK_DIVIDE

(* The KeyId of F1 is 272, and the others follow it (win/input.sats, KeyId). *)
fn function_key(key: VirtualKey):<> KeyId =
    if key < VK_F1 then
        0
    else if key <= VK_F12 then
        272 + (key - VK_F1)
    else
        0

fn named_key(key: VirtualKey):<> KeyId =
    if key = VK_LEFT then
        key_code(KeyLeft())
    else if key = VK_RIGHT then
        key_code(KeyRight())
    else if key = VK_UP then
        key_code(KeyUp())
    else if key = VK_DOWN then
        key_code(KeyDown())
    else if key = VK_BACK then
        key_code(KeyBackspace())
    else if key = VK_DELETE then
        key_code(KeyDelete())
    else if key = VK_HOME then
        key_code(KeyHome())
    else if key = VK_END then
        key_code(KeyEnd())
    else if key = VK_RETURN then
        key_code(KeyReturn())
    else if key = VK_TAB then
        key_code(KeyTab())
    else if key = VK_ESCAPE then
        key_code(KeyEscape())
    else if key = VK_PRIOR then
        key_code(KeyPageUp())
    else if key = VK_NEXT then
        key_code(KeyPageDown())
    else
        function_key(key)

(* ---- Its character ---- *)

(* The letter or the digit a virtual key is numbered by; 0 for any other. *)
fn numbered_letter(key: VirtualKey):<> KeySymbol =
    if key < CHAR_ZERO then
        0
    else if key <= CHAR_NINE then
        key
    else if key < CHAR_UPPER_A then
        0
    else if key <= CHAR_UPPER_Z then
        key
    else
        0

(* The symbols of the printable ASCII characters are the characters; 0 for any other. *)
fn ascii_symbol(unit: Half):<> KeySymbol =
    if unit < CHAR_SPACE then
        0
    else if unit <= CHAR_TILDE then
        unit
    else
        0

(* Control makes another character of what the key types, so the key is asked what it types without it; where that is not
   ASCII, as on every key of an Arabic layout, the virtual key says the letter. *)
fn symbol_of(pressed: KeyPressed):<> KeySymbol =
    if pressed.mods.ctrl then let
        val symbol = ascii_symbol(pressed.plain)
    in
        if symbol > 0 then
            symbol
        else
            numbered_letter(pressed.key)
    end else
        ascii_symbol(pressed.typed)

(* ---- The event ---- *)

fn key_told(mods: Mods, key: KeyId, letter: KeyChar):<> WindowEvent =
    @{
        kind = KindKey(),
        x = 0,
        y = 0,
        button = ReadNoButton(),
        mods = mods,
        key = key,
        letter = letter
    }

implement key_event(pressed) = let
    val named = named_key(pressed.key)
in
    if named > 0 then
        key_told(pressed.mods, named, 0)
    else if is_of_pad(pressed.key) then
        key_told(pressed.mods, 0, 0)
    else let
        val symbol = symbol_of(pressed)
    in
        key_told(pressed.mods, symbol_key(symbol), symbol_letter(symbol))
    end
end

implement text_event() = event_bare(KindKey())

implement unit_with_control(key) =
    if key = VK_RETURN then
        CHAR_CR
    else if key = VK_TAB then
        CHAR_TAB
    else
        0
