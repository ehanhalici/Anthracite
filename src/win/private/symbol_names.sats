(* The names of the key symbols, as a keyboard map writes them. *)
staload "mem.sats"
staload "foundation/arith.sats"

(* The symbol a keyboard map names: SYMBOL_UNKNOWN for a name that is none of the program's. *)
stadef SYMBOL_UNKNOWN = ~1
typedef SymbolRead = [s:int | s >= SYMBOL_UNKNOWN] int(s)

(* The symbol whose name is the size bytes at at: one of keysymdef.h, U and the number of a character, or
   the number of the symbol itself (a digit alone is the symbol of the digit). *)
fun symbol_named{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> SymbolRead
