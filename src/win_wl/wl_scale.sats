(* Lengths and places between the two pixels of a Wayland window. The compositor counts in its own (logical)
   ones; the program draws in those of the screen. A scale says how many of the second make one of the first,
   in 120ths, as the protocol's fractional scale does: 120 is one to one, 180 is one and a half. Pure. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/event_words.sats"
staload "win_wl/wl_wire.sats"

stadef SCALE_ONE = 120
stadef SCALE_MIN = 60
stadef SCALE_MAX = 960

macdef SCALE_ONE = 120
macdef SCALE_MIN = 60
macdef SCALE_MAX = 960

typedef Scale = [s:int | SCALE_MIN <= s; s <= SCALE_MAX] int(s)

(* A length in logical pixels: at SCALE_MAX it is still a PxPos. *)
stadef LOGICAL_MAX = 2097152

macdef LOGICAL_MAX = 2097152

typedef Logical = [v:pos | v <= LOGICAL_MAX] int(v)
typedef LogicalOr0 = [v:nat | v <= LOGICAL_MAX] int(v)

(* What the compositor told of the scale, each 0 while it told nothing: the fractional one in 120ths, the
   whole one of the surface, and the whole one of the screens it is on. The most exact one counts; one beyond
   the range counts as the end it is past. *)
fun scale_of(fractional: Nat, surface: Nat, screens: Nat):<> Scale

(* A length in screen pixels, a half up; at least one. *)
fun scaled(length: Logical, scale: Scale):<> PxPos
(* The logical length nearest to n screen pixels, and the least one that covers them. *)
fun unscaled{n:pos | n <= 65536}(n: int(n), scale: Scale):<> Logical
fun unscaled_up{n:pos | n <= 65536}(n: int(n), scale: Scale):<> Logical
(* A place the protocol tells in 256ths of a logical pixel: the screen pixel it lies in, or the reject value
   when that is no coordinate (win/event_words.sats). *)
fun scaled_place(place: Word, scale: Scale):<> PxRead
