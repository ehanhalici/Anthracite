(* The numbers of a window event, each with the values it can have. A window backend reads each word of
   the window system once, through the gate of its field; src/ingress rejects what a gate refused. *)
staload "foundation/pixel.sats"

(* A gate answers the word as it is when it is a value of the field, else the reject value of the
   field's type, which no decoder of src/ingress takes for a value. *)

(* A screen coordinate (a window size, a pointer point): within PX_MAX either side of the origin, or
   PX_REJECTED, below every Px. *)
stadef PX_REJECTED = ~16777217
typedef PxRead = [v:int | PX_REJECTED <= v; v <= PX_MAX] int(v)

fun event_px_read{v:int}(v: int(v)):<> [r:int |
    (~PX_MAX <= v && v <= PX_MAX && r == v) || ((v < ~PX_MAX || v > PX_MAX) && r == PX_REJECTED)
] int(r)

(* The buttons a window event names: 1-3 press and release, 4 and 5 turn the wheel. *)
datatype ButtonRead =
    | ReadLeft
    | ReadMiddle
    | ReadRight
    | ReadWheelUp
    | ReadWheelDown
    | ReadNoButton

fun event_button_read{b:int}(button: int(b)):<> ButtonRead

(* The key id the window backend made of the key, or KEY_CODE_REJECTED. *)
stadef KEY_CODE_REJECTED = ~1
typedef KeyCodeRead = [k:int | KEY_CODE_REJECTED <= k; k <= 283] int(k)

fun event_key_read{k:int}(k: int(k)):<> [r:int |
    (0 <= k && k <= 283 && r == k) || ((k < 0 || k > 283) && r == KEY_CODE_REJECTED)
] int(r)

(* The letter of a key: 0 when it has none, KEY_CHAR_REJECTED outside KeyChar. *)
stadef KEY_CHAR_REJECTED = ~1
typedef KeyCharRead = [c:int | KEY_CHAR_REJECTED <= c; c <= 122] int(c)

fun event_letter_read{c:int}(c: int(c)):<> [r:int |
    (0 <= c && c <= 122 && r == c) || ((c < 0 || c > 122) && r == KEY_CHAR_REJECTED)
] int(r)

(* How many of a buffer's m bytes the C side says it wrote: a count in the buffer, TEXT_NEGATIVE, or
   TEXT_TOO_LARGE for one beyond it. *)
stadef TEXT_NEGATIVE = ~1
stadef TEXT_TOO_LARGE = ~2
typedef TextCount(m:int) = [n:int | TEXT_TOO_LARGE <= n; n <= m] int(n)

fun event_text_count{m:nat}{n:int}(cap: int(m), n: int(n)):<> [r:int |
    (0 <= n && n <= m && r == n) || (n < 0 && r == TEXT_NEGATIVE) || (n > m && r == TEXT_TOO_LARGE)
] int(r)
