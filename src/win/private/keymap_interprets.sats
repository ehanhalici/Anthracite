(* What a keyboard map makes of a symbol on a key (xkb_compatibility): which virtual modifier the key's
   real ones then have the name of, and whether the key repeats. What else it says, the actions and the lamps,
   is the compositor's business. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "win/key_symbol.sats"
staload "win/private/symbol_names.sats"
staload "win/private/keymap_index.sats"
staload "win/private/keymap_modifiers.sats"

(* How the modifiers of a key must lie to those an interpretation names. *)
datatype Matching =
    | MatchExactly
    | MatchAll
    | MatchNone
    | MatchAny
    | MatchAnyOrNone

(* symbol 0 is any symbol. first_only: only the first level of the key's first layout has its modifiers. *)
typedef Interpret = @{
    symbol = KeySymbol,
    matching = Matching,
    mods = ByteValue,
    virtual = VirtualRead,
    first_only = bool,
    repeats = bool
}

stadef INTERPRETS = 256
typedef InterpretCount = natLte(INTERPRETS)
vtypedef Interprets = [l:addr] arrayptr(Interpret, l, INTERPRETS)

fun interprets_make():<1> Interprets
fun interprets_free(interprets: Interprets):<1> void

(* The section's interpretations, count of them; its virtual modifiers go to virtuals. A count of INTERPRETS
   says that there was no room left. *)
fun interprets_read{m:nat | m <= SZ_MAX}(
    text: !BufN(m),
    compat: Section(m),
    virtuals: !VirtualModifiers(m),
    interprets: !Interprets
):<!wrt> InterpretCount

(* Where a symbol stands on its key: on the first level of the first layout, on that of another, or above. An
   interpretation of the first level only (useModMapMods = level1) is not asked for the modifiers of a key
   above it, and gives them a virtual one in the first place alone. *)
datatype SymbolPlace =
    | FirstPlace
    | FirstLevel
    | OtherPlace

(* The interpretation of a symbol (SYMBOL_UNKNOWN is one the program has no number for) on a key with those real
   modifiers: the most particular that fits, one that names the symbol before one for any. ~1 for none. *)
fun interpret_of{n:nat | n <= INTERPRETS}(
    interprets: !Interprets,
    count: int(n),
    symbol: SymbolRead,
    place: SymbolPlace,
    mods: ByteValue
):<> [r:int | ~1 <= r; r < n] int(r)
