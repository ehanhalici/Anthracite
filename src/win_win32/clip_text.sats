(* Text on its way to and from the clipboard: its lines end in a line feed here and in a carriage return with one on
   Windows. Pure: no window, no call of Windows. *)
staload "mem.sats"
staload "foundation/arith.sats"

(* A copy of the text whose lines end as Windows has them; one that ends so already stays. *)
fun text_for_windows(text: !Buf):<1> Buf

(* What of a text went where it was to go: the bytes written, and whether there was more than fits. *)
datatype TextTaken(int) =
    | {n:nat} TextWhole(n)
    | {n:nat} TextCut(n)

(* The text with its lines ended by a line feed alone goes to dst; one longer than cap ends before the character that does
   not fit. *)
fun text_from_windows{c:nat | c <= SZ_MAX}(
    text: !Buf,
    dst: !BufN(c),
    cap: int(c)
):<!wrt> [n:nat | n <= c] @(TextTaken(n), int(n))

(* How many units stand before the unit of 0, of those in the first b bytes: all of them when there is no 0. *)
fun units_before_zero{m,b:nat | b <= m; m <= SZ_MAX}(
    units: !BufN(m),
    bytes: int(b)
):<> [u:nat | 2 * u <= b] int(u)
