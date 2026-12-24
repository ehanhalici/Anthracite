(* What a window with several buffers in turn has to work out: which of them the next frame goes into, how much
   memory one gets, and in which parts a frame is told to the compositor. Pure. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/frame_out.sats"
staload "win_wl/wl_surface.sats"
staload "surf_cpu_wl/surf_state.sats"

(* What a place has for a frame: the age its buffer holds the frame at, none when it has another size, and the
   words of its memory. *)
typedef PlaceWorth = @{
    age = AgeOfFrame,
    words = natLte(FRAME_WORDS_MAX)
}

(* Whether a frame goes into the first of two places with less work: the later the age, the fewer rows are
   copied; without one, the larger the memory, the likelier it is enough. *)
fun is_worth_more(a: PlaceWorth, b: PlaceWorth):<> bool

(* How many words a place gets for a frame of n, when the c it had were too few (0: it had none). A window that
   grows goes on growing as a rule: it gets a quarter more than it needs, and not new memory for every step. *)
fun words_given{n:pos | n <= FRAME_WORDS_MAX}{c:nat}(
    n: int(n),
    had: int(c)
):<> [m:int | n <= m; m <= FRAME_WORDS_MAX] int(m)

(* The rows y0 .. y1 of a frame w pixels wide are told too, as a part of their own after the n there are. When
   there is room for no more, the last part, which begins at row s, reaches down to them. The answer: how many
   parts there are now, and where the last one begins. *)
fun rows_told{n:nat | n <= FRAME_PARTS}{s,y0,y1:nat | s <= y0; y0 < y1; y1 <= PX_MAX}(
    parts: &(@[FramePart][FRAME_PARTS]) >> _,
    n: int(n),
    s: int(s),
    w: PxPos,
    y0: int(y0),
    y1: int(y1)
):<!wrt> [k,t:nat | k <= FRAME_PARTS; t <= y0] @(int(k), int(t))
