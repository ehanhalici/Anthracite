(* What a key means, whichever window system told it: pure tables from a key symbol to the key, the letter
   and the character it stands for. *)
staload "win/input.sats"
staload "data_text/unicode/unicode_scalar.sats"

(* A key symbol: the number X11 (keysymdef.h) and the keyboard maps of Wayland (xkb) give a key's meaning. 0
   is none. *)
typedef KeySymbol = [s:nat] int(s)

(* The key of a symbol, 0 when the program has no name for it; its letter or digit, 0 when it is none. *)
fun symbol_key(symbol: KeySymbol):<> KeyId
fun symbol_letter(symbol: KeySymbol):<> KeyChar
(* The character a symbol types by itself (a control character for Return, Tab, Escape and the like); 0 when
   it types none, as a modifier, an arrow and a dead accent do. *)
fun symbol_char(symbol: KeySymbol):<> UnicodeScalar

(* The modifiers held or locked, one bit each: Shift 1, Lock 2, Control 4, Mod1 (Alt) 8, Mod2 16, Mod3 32,
   Mod4 64, Mod5 128. *)
typedef ModifierState = [m:nat | m < 256] int(m)

fun modifiers_told(state: ModifierState):<> Mods
