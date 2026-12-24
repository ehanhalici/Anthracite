(* The contents of selections on their way through pipes (win_wl/wl_transfer.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"

staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"
staload "foundation/instant.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "mem.sats"
staload "os_posix/descriptor.sats"
staload "os_posix/wait.sats"
staload "win_wl/wl_descriptor.sats"
staload "win_wl/wl_transfer.sats"

(* Five seconds. *)
#define STUCK_NANOS 5000000000LL

fn given_up_at(now: Instant):<> Deadline = now + STUCK_NANOS

(* The earlier of two moments, either of which may be none. *)
fn sooner(a: Deadline, b: Deadline):<> Deadline =
    if a <= 0LL then
        b
    else if b <= 0LL then
        a
    else if a < b then
        a
    else
        b

(* ---- Out of the window ---- *)

implement giving_free(giving) = giving_freed(giving) where
{
    fun giving_freed{n:nat} .<n>. (giving: Giving(n)):<1> void =
        case+ giving of
        | ~GivingNone() => ()
        | ~GivingMore(pf | fd, bytes, _, _, _, rest) => let
                val () = descriptor_close(pf | fd)
                val () = bufn_free(bytes)
            in
                giving_freed(rest)
            end
}

implement giving_count(giving) = giving_counted(giving, 0) where
{
    fun giving_counted{n,k:nat | n + k <= GIVING_MAX} .<n>. (
        giving: !Giving(n),
        k: int(k)
    ):<> int(n + k) =
        case+ giving of
        | GivingNone() => k
        | GivingMore(_ | _, _, _, _, _, rest) => giving_counted(rest, k + 1)
}

implement giving_add(pf | giving, fd, bytes, e, now) =
    giving := GivingMore(pf | fd, bytes, 0, e, given_up_at(now), giving)

(* The calls one pipe takes before the others have their turn. *)
#define WRITES_MAX 64

(* The byte that is the next to go: e when all of them went, or when nobody reads them. *)
fun bytes_given{d:nat}{c:nat | c <= SZ_MAX}{s,e:nat | s < e; e <= c}{b:nat} .<b>. (
    pf: !FdHeld(d) | fd: int(d),
    bytes: !BufN(c),
    s: int(s),
    e: int(e),
    left: Budget(b)
):<1> [o:int | s <= o; o <= e] int(o) =
    if budget_left(left) > 0 then let
        val put = pipe_write(pf | fd, bytes, s, e - s)
    in
        if put > 0 then (
            if s + put < e then
                bytes_given(pf | fd, bytes, s + put, e, budget_spend(left))
            else
                e
        ) else if put = MOVED_LATER then
            s
        else
            e
    end else
        s

(* The pipe of the first is closed, and the others stay. *)
fn first_over{n:pos}(giving: &Giving(n) >> Giving(n - 1)):<1> void =
    case+ giving of
    | ~GivingMore(pf | fd, bytes, _, _, _, rest) => let
            val () = descriptor_close(pf | fd)
            val () = bufn_free(bytes)
        in
            giving := rest
        end

datatype FirstFate =
    | FirstWaits
    | FirstOver

(* The first pipe takes what it has room for. *)
fn first_goes{n:pos}(giving: &Giving(n) >> _, now: Instant):<1> FirstFate =
    case+ giving of
    | @GivingMore(pf | fd, bytes, s, e, due, _) => let
            val o = bytes_given(pf | fd, bytes, s, e, budget_make(WRITES_MAX))
        in
            if o >= e then let
                val () = fold@(giving)
            in
                FirstOver()
            end else if o > s then let
                val () = s := o
                val () = due := given_up_at(now)
                val () = fold@(giving)
            in
                FirstWaits()
            end else if now >= due then let
                val () = fold@(giving)
                val () = println!("event=selection_write status=failed reason=timeout")
            in
                FirstOver()
            end else let
                val () = fold@(giving)
            in
                FirstWaits()
            end
        end

fun giving_all{n:nat | n <= GIVING_MAX} .<n,1>. (
    giving: &Giving(n) >> Giving(m),
    now: Instant
):<1> #[m:nat | m <= n] void =
    case+ giving of
    | GivingNone() => ()
    | GivingMore(_ | _, _, _, _, _, _) => (
            case+ first_goes(giving, now) of
            | FirstOver() => let
                    val () = first_over(giving)
                in
                    giving_all(giving, now)
                end
            | FirstWaits() => rest_goes(giving, now)
        )

and rest_goes{n:pos | n <= GIVING_MAX} .<n,0>. (
    giving: &Giving(n) >> Giving(m),
    now: Instant
):<1> #[m:pos | m <= n] void = let
    val+ @GivingMore(_ | _, _, _, _, _, rest) = giving
    val () = giving_all(rest, now)
in
    fold@(giving)
end

implement giving_go(giving, now) = giving_all(giving, now)

implement giving_due(giving) = due_among(giving, 0LL) where
{
    fun due_among{n:nat} .<n>. (giving: !Giving(n), first: Deadline):<> Deadline =
        case+ giving of
        | GivingNone() => first
        | GivingMore(_ | _, _, _, _, due, rest) => due_among(rest, sooner(first, due))
}

implement giving_listened(giving, places, i) = all_listened(giving, places, i) where
{
    fun all_listened{n,i:nat | i + n <= LISTENED_MAX} .<n>. (
        giving: !Giving(n),
        places: &(@[Listened][LISTENED_MAX]) >> _,
        i: int(i)
    ):<!wrt> void =
        case+ giving of
        | GivingNone() => ()
        | GivingMore(_ | fd, _, _, _, _, rest) => let
                val () = places.[i] := listened(fd, ListenWrite())
            in
                all_listened(rest, places, i + 1)
            end
}

(* ---- Into the window ---- *)

implement pasted_free(pasted) =
    case+ pasted of
    | ~PastedNone() => ()
    | ~PastedBytes(bytes, _) => bufn_free(bytes)

implement taking_free(taking) =
    case+ taking of
    | ~TakingNone() => ()
    | ~TakingFrom(pf | fd, bytes, _, _) => let
            val () = descriptor_close(pf | fd)
        in
            bufn_free(bytes)
        end

(* What a pipe holds. *)
#define PASTE_BYTES_FIRST 65536

implement taking_make(pf | fd, now) =
    TakingFrom(pf | fd, bufn_make(PASTE_BYTES_FIRST), 0, given_up_at(now))

datatype ReadFate =
    (* more is to come *)
    | ReadWaits
    (* the other program closed the pipe, or as much came as is read *)
    | ReadWhole
    | ReadFailed
    | ReadStuck

(* The calls that read in one go: what came of a whole paste, and no more than a frame has time for. *)
#define READS_MAX 128

(* The room for the bytes is twice as much, up to all a paste can have. *)
fn room_doubled{c:pos | c < PASTE_BYTES_MAX}(
    bytes: &BufN(c) >> BufN(m),
    c: int(c)
):<1> #[m:pos | c < m; m <= PASTE_BYTES_MAX] int(m) = let
    val m = (
        if 2 * c <= PASTE_BYTES_MAX then
            2 * c
        else
            PASTE_BYTES_MAX
    ): [m:pos | c < m; m <= PASTE_BYTES_MAX] int(m)
    val more = bufn_make(m)
    val () = bufn_copy(more, 0, bytes, 0, c)
    val () = bufn_free(bytes)
    val () = bytes := more
in
    m
end

(* Reads on until the pipe is empty or its end came. *)
fun bytes_taken{d:nat}{c:pos | c <= PASTE_BYTES_MAX}{n:nat | n <= c}{b:nat} .<b>. (
    pf: !FdHeld(d) | fd: int(d),
    bytes: &BufN(c) >> BufN(m),
    c: int(c),
    n: &int(n) >> int(k),
    left: Budget(b)
):<1> #[m:pos; k:nat | m <= PASTE_BYTES_MAX; n <= k; k <= m] ReadFate =
    if n >= PASTE_BYTES_MAX then
        ReadWhole()
    else if budget_left(left) = 0 then
        ReadWaits()
    else if n >= c then let
        val m = room_doubled(bytes, c)
    in
        bytes_taken(pf | fd, bytes, m, n, budget_spend(left))
    end else let
        val got = descriptor_read(pf | fd, bytes, n, c - n)
    in
        if got > 0 then let
            val () = n := n + got
        in
            bytes_taken(pf | fd, bytes, c, n, budget_spend(left))
        end else if got = MOVED_END then
            ReadWhole()
        else if got = MOVED_LATER then
            ReadWaits()
        else
            ReadFailed()
    end

fn taken_over(taking: Taking, fate: ReadFate):<1> TakingFate =
    case+ taking of
    | ~TakingNone() => TakingDone(PastedNone())
    | ~TakingFrom(pf | fd, bytes, n, _) => let
            val () = descriptor_close(pf | fd)
        in
            case+ fate of
            | ReadWhole() => TakingDone(PastedBytes(bytes, n))
            | ReadWaits() => TakingDone(PastedBytes(bytes, n))
            | ReadFailed() => let
                    val () = println!("event=selection_read status=failed reason=broken_pipe")
                    val () = bufn_free(bytes)
                in
                    TakingDone(PastedNone())
                end
            | ReadStuck() => let
                    val () = println!("event=selection_read status=failed reason=timeout")
                    val () = bufn_free(bytes)
                in
                    TakingDone(PastedNone())
                end
        end

fn taking_ended(taking: &Taking >> _, fate: ReadFate):<1> TakingFate = let
    val over = taking
    val () = taking := TakingNone()
in
    taken_over(over, fate)
end

implement taking_go(taking, now) =
    case+ taking of
    | TakingNone() => TakingWaits()
    | @TakingFrom(pf | fd, bytes, n, due) => let
            val before = n
            val c = bufn_capacity(bytes)
            val fate = bytes_taken(pf | fd, bytes, c, n, budget_make(READS_MAX))
            val until = (if n > before then given_up_at(now) else due): Deadline
            val () = due := until
            val late = now >= until
            val () = fold@(taking)
        in
            case+ fate of
            | ReadWaits() => (
                    if ~late then
                        TakingWaits()
                    else
                        taking_ended(taking, ReadStuck())
                )
            | ReadWhole() => taking_ended(taking, fate)
            | ReadFailed() => taking_ended(taking, fate)
            | ReadStuck() => taking_ended(taking, fate)
        end

implement taking_due(taking) =
    case+ taking of
    | TakingNone() => 0LL
    | TakingFrom(_ | _, _, _, due) => due

implement taking_listened(taking) =
    case+ taking of
    | TakingNone() => listened(~1, ListenRead())
    | TakingFrom(_ | fd, _, _, _) => listened(fd, ListenRead())
