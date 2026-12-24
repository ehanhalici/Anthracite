(* What the surface of a Wayland window works out (surf_cpu_wl/frame_places.sats): the better of two places,
   the memory of one, and the parts a frame is told in, for every number of them up to more than there are. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "foundation/pixel.sats"
staload "win_wl/wl_surface.sats"
staload "surf_cpu_wl/surf_state.sats"
staload "surf_cpu_wl/frame_places.sats"

(* One failed check, named. *)
fn check(what: string, ok: bool): [x:nat | x <= 1] int(x) = let
    val () =
        if ok then
            ()
        else
            println!("event=check status=failed what=", what)
in
    test_miss(ok)
end

(* ---- Places ---- *)

fn is_better(age: ullint, words: natLte(1000), other: ullint, than: natLte(1000)): bool =
    is_worth_more(@{age = age, words = words}, @{age = other, words = than})

fn places_wrong(): Nat =
    check("later_age", is_better(8ull, 1, 7ull, 1000))
        + check("earlier_age", ~is_better(7ull, 1000, 8ull, 1))
        + check("any_age_before_none", is_better(1ull, 0, 0ull, 1000))
        + check("larger_memory", is_better(0ull, 11, 0ull, 10))
        + check("smaller_memory", ~is_better(0ull, 10, 0ull, 11))
        + check("the_same", ~is_better(5ull, 10, 5ull, 10))
        + check("past_32_bits", is_better(4294967296ull, 0, 4294967295ull, 0))

(* ---- Memory ---- *)

fn memory_wrong(): Nat =
    check("first_memory", words_given(792000, 0) = 792000)
        + check("more_memory", words_given(1000, 999) = 1250)
        + check("one_word", words_given(1, 1) = 1)
        + check("four_words", words_given(4, 3) = 5)
        + check("the_most", words_given(FRAME_WORDS_MAX, 0) = FRAME_WORDS_MAX)
        + check("more_than_the_most", words_given(FRAME_WORDS_MAX, 7) = FRAME_WORDS_MAX)
        + check("just_below", words_given(214748364, 7) = FRAME_WORDS_MAX)
        + check("last_whole_quarter", words_given(214748360, 7) = 268435450)

(* ---- Parts ---- *)

(* Run k of a frame: three rows from row 10 * k on. *)
#define RUN_STEP 10
#define RUN_ROWS 3
#define WIDTH 700
#define RUNS_MOST 40

(* What the first runs, k .. runs of them still to come, are told as. *)
fun runs_told
    {k,runs:nat | k <= runs; runs <= RUNS_MOST}
    {n:nat | n <= FRAME_PARTS}
    {s:nat | s <= RUN_STEP * k}
    .<runs-k>.
(
    parts: &(@[FramePart][FRAME_PARTS]) >> _,
    k: int(k),
    runs: int(runs),
    n: int(n),
    s: int(s)
): natLte(FRAME_PARTS) =
    if k < runs then let
        val y = RUN_STEP * k
        val @(n, s) = rows_told(parts, n, s, WIDTH, y, y + RUN_ROWS)
    in
        runs_told(parts, k + 1, runs, n, s)
    end else
        n

(* Part i is run i, but the last one of all there can be: it reaches to the end of the last run. *)
fun parts_wrong{i,n:nat | i <= n; n <= FRAME_PARTS} .<n-i>. (
    parts: &(@[FramePart][FRAME_PARTS]),
    i: int(i),
    n: int(n),
    runs: natLte(RUNS_MOST),
    wrong: Nat
): Nat =
    if i < n then let
        val part = parts.[i]
        val last = (if i = FRAME_PARTS - 1 then runs - 1 else i): Int
        val whole = part.x = 0 andalso part.w = WIDTH
        val placed = part.y = RUN_STEP * i andalso part.y + part.h = RUN_STEP * last + RUN_ROWS
    in
        parts_wrong(parts, i + 1, n, runs, wrong + check("part", whole andalso placed))
    end else
        wrong

fun frames_wrong{runs:nat | runs <= RUNS_MOST + 1} .<RUNS_MOST+1-runs>. (
    runs: int(runs),
    wrong: Nat
): Nat =
    if runs <= RUNS_MOST then let
        val nothing = @{x = 0, y = 0, w = 0, h = 0}: FramePart
        var parts = @[FramePart][FRAME_PARTS] (nothing)
        val n = runs_told(parts, 0, runs, 0, 0)
        val counted = check("count", n = min(runs, FRAME_PARTS))
    in
        frames_wrong(runs + 1, parts_wrong(parts, 0, n, runs, wrong + counted))
    end else
        wrong

implement main() = let
    val wrong = places_wrong() + memory_wrong() + frames_wrong(0, 0)
    val () = println!("event=frame_places_contracts wrong=", wrong)
in
    if wrong = 0 then 0 else 1
end
