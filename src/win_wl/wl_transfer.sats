(* The contents of selections on their way: out of the window into the pipes other programs read, and into it
   out of the pipe another program writes. Nothing here waits: what cannot go on now goes on when
   win_wl/wl_link.dats has listened to the pipes, and a pipe that takes or gives nothing for STUCK_NANOS is
   given up. *)
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "mem.sats"
staload "os_posix/descriptor.sats"
staload "os_posix/wait.sats"

(* The pipes written to at the same time; one more is read. *)
stadef GIVING_MAX = 4

macdef GIVING_MAX = 4

(* The most bytes of a selection that are read: what the X11 window reads of one. *)
stadef PASTE_BYTES_MAX = 4194304

macdef PASTE_BYTES_MAX = 4194304

(* ---- Out of the window ---- *)

(* The pipe, the contents, the bytes s .. e - 1 of them that are still to go, and when it is given up. *)
datavtype Giving(int) =
    | GivingNone(0) of ()
    | {n:nat}{d:nat}{c:nat | c <= SZ_MAX}{s,e:nat | s < e; e <= c} GivingMore(n + 1) of (
          FdHeld(d) | int(d),
          BufN(c),
          int(s),
          int(e),
          Deadline,
          Giving(n)
      )

fun giving_free{n:nat}(giving: Giving(n)):<1> void
fun giving_count{n:nat | n <= GIVING_MAX}(giving: !Giving(n)):<> int(n)
(* The e bytes begin to go into the pipe, which is closed after them. *)
fun giving_add{n:nat | n < GIVING_MAX}{d:nat}{e:pos; c:nat | e <= c; c <= SZ_MAX}(
    pf: FdHeld(d) | giving: &Giving(n) >> Giving(n + 1),
    fd: int(d),
    bytes: BufN(c),
    e: int(e),
    now: Instant
):<!wrt> void
(* Every pipe takes what it has room for. *)
fun giving_go{n:nat | n <= GIVING_MAX}(
    giving: &Giving(n) >> Giving(m),
    now: Instant
):<1> #[m:nat | m <= n] void

(* ---- Into the window ---- *)

(* What came of a selection: the first n bytes. *)
datavtype Pasted =
    | PastedNone of ()
    | {c:nat | c <= SZ_MAX}{n:nat | n <= c} PastedBytes of (BufN(c), int(n))

fun pasted_free(pasted: Pasted):<1> void

datavtype Taking =
    | TakingNone of ()
    | {d:nat}{c:pos | c <= PASTE_BYTES_MAX}{n:nat | n <= c} TakingFrom of (
          FdHeld(d) | int(d),
          BufN(c),
          int(n),
          Deadline
      )

fun taking_free(taking: Taking):<1> void
fun taking_make{d:nat}(pf: FdHeld(d) | fd: int(d), now: Instant):<1> Taking

datavtype TakingFate =
    (* there is nothing to take, or more is to come *)
    | TakingWaits of ()
    (* all of it came, or it is known that nothing will *)
    | TakingDone of Pasted

fun taking_go(taking: &Taking >> _, now: Instant):<1> TakingFate

(* ---- What a wait has to know ---- *)

(* When the first of them is given up, below 0 when there is none. *)
fun giving_due{n:nat}(giving: !Giving(n)):<> Deadline
fun taking_due(taking: !Taking):<> Deadline
fun taking_listened(taking: !Taking):<> Listened
(* The pipes from the place i on. *)
fun giving_listened{n,i:nat | i + n <= LISTENED_MAX}(
    giving: !Giving(n),
    listened: &(@[Listened][LISTENED_MAX]) >> _,
    i: int(i)
):<!wrt> void
