#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "win/private/symbol_numbers.hats"

staload "win/input.sats"
staload "win/key_symbol.sats"
staload "win/private/symbol_tables.sats"
staload "data_text/unicode/unicode_scalar.sats"

(* ---- Keys and letters ---- *)

(* The symbols of the printable ASCII characters are the characters. *)
fn lower_case{c:nat | c <= 126}(c: int(c)):<> [r:nat | r <= 126] int(r) =
    if c < CHAR_UPPER_A then
        c
    else if c <= CHAR_UPPER_Z then
        c + 32
    else
        c

implement symbol_letter(symbol) =
    if symbol < CHAR_ZERO then
        0
    else if symbol <= CHAR_NINE then
        symbol
    else if symbol < CHAR_UPPER_A then
        0
    else if symbol <= CHAR_UPPER_Z then
        symbol + 32
    else if symbol < CHAR_LOWER_A then
        0
    else if symbol <= CHAR_LOWER_Z then
        symbol
    else
        0

(* The KeyId of F1 is 272, and the others follow it (win/input.sats, KeyId). *)
fn function_key(symbol: KeySymbol):<> KeyId =
    if symbol < XK_F1 then
        0
    else if symbol <= XK_F12 then
        272 + (symbol - XK_F1)
    else
        0

(* A key with a name, on the main part of the keyboard or on its number pad. *)
fn named_key(symbol: KeySymbol):<> KeyId =
    if symbol = XK_Left orelse symbol = XK_KP_Left then
        key_code(KeyLeft())
    else if symbol = XK_Right orelse symbol = XK_KP_Right then
        key_code(KeyRight())
    else if symbol = XK_Up orelse symbol = XK_KP_Up then
        key_code(KeyUp())
    else if symbol = XK_Down orelse symbol = XK_KP_Down then
        key_code(KeyDown())
    else if symbol = XK_BackSpace then
        key_code(KeyBackspace())
    else if symbol = XK_Delete orelse symbol = XK_KP_Delete then
        key_code(KeyDelete())
    else if symbol = XK_Home orelse symbol = XK_KP_Home then
        key_code(KeyHome())
    else if symbol = XK_End orelse symbol = XK_KP_End then
        key_code(KeyEnd())
    else if symbol = XK_Return orelse symbol = XK_KP_Enter then
        key_code(KeyReturn())
    else if symbol = XK_Tab orelse symbol = XK_KP_Tab orelse symbol = XK_ISO_Left_Tab then
        key_code(KeyTab())
    else if symbol = XK_Escape then
        key_code(KeyEscape())
    else if symbol = XK_Page_Up orelse symbol = XK_KP_Page_Up then
        key_code(KeyPageUp())
    else if symbol = XK_Page_Down orelse symbol = XK_KP_Page_Down then
        key_code(KeyPageDown())
    else
        function_key(symbol)

implement symbol_key(symbol) =
    if symbol < CHAR_SPACE then
        0
    else if symbol <= CHAR_TILDE then
        lower_case(symbol)
    else
        named_key(symbol)

(* ---- Characters ---- *)

(* A symbol numbered as its character: the half of a surrogate pair is no character. *)
fn numbered_char(c: Nat):<> UnicodeScalar =
    if c < 0xD800 then
        c
    else if c <= 0xDFFF then
        0
    else if c < 0x110000 then
        c
    else
        0

implement symbol_char(symbol) =
    if symbol < CHAR_SPACE then
        0
    else if symbol < 0x100 then (
        if symbol >= 0x7F andalso symbol < 0xA0 then
            0
        else
            symbol
    ) else if symbol >= XK_UNICODE then
        numbered_char(symbol - XK_UNICODE)
    else
        symbol_listed_char(symbol)

(* ---- Modifiers ---- *)

implement modifiers_told(state) =
    @{ctrl = (state / 4) % 2 = 1, shift = state % 2 = 1, alt = (state / 8) % 2 = 1}
