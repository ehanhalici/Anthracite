(* Text as the calls of Windows take and give it: units of 16 bits (UTF-16), and the way from and to the
   UTF-8 of the program. Pure: no call is made here. *)
staload "foundation/arith.sats"
staload "mem.sats"

(* u units, each two bytes, the lower one first, and a unit of 0 behind them. *)
datavtype Wide =
    {n,u:nat | 2 * u + 2 <= n; n <= SZ_MAX} WideOf of (BufN(n), int(u))

fun wide_free(w: Wide):<!ntm,!ref,!wrt> void
fun wide_units(w: !Wide):<> [u:nat] int(u)
(* The first unit, for a call that reads up to the unit of 0; w keeps the bytes. *)
fun wide_ptr(w: !Wide):<> ptr

datavtype WideRead =
    | WideReady of Wide
    (* the bytes are no UTF-8, hold a 0, or are too many: a call would mean another text *)
    | WideRefused of ()

(* The bytes of text up to its length. *)
fun wide_of(text: !Buf):<1> WideRead
fun wide_of_cstr(text: string):<1> WideRead

(* Appends the first u units of units to text, and tells whether that says them exactly: half a pair of
   surrogates is no character, and U+FFFD stands for it. *)
fun text_of_wide{m,u:nat | 2 * u <= m; m <= SZ_MAX}(
    units: !BufN(m),
    u: int(u),
    text: &Buf >> _
):<1> bool
