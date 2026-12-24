(* The tables of the key symbols (symbol_rows.hats): what is not told by the number of a symbol itself. *)
staload "win/key_symbol.sats"
staload "data_text/unicode/unicode_scalar.sats"

(* The character of a symbol from before the symbols numbered as their character (keysymdef.h: Latin-2 to
   Latin-9, Arabic, punctuation, the number pad); 0 when it has none. *)
fun symbol_listed_char(symbol: KeySymbol):<> UnicodeScalar

(* The capital of a letter, the symbol itself when it has none. *)
fun symbol_upper(symbol: KeySymbol):<> KeySymbol
(* Whether a symbol is a letter of that case: what the type of a key is found from when its map names none. *)
fun symbol_is_lower(symbol: KeySymbol):<> bool
fun symbol_is_upper(symbol: KeySymbol):<> bool
