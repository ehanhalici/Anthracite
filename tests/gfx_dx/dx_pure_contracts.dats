(* What the device of Direct3D 11 works out without it (gfx_dx/dx_numbers.sats, gfx_dx/dx_answer.dats): the constants where
   the programs read them, the place of each batch in the ring of vertices, the edges of a clip, and what an answer
   means. It runs on every system. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "airlock.sats"
staload "mem.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx_gpu/gpu_dev.sats"
staload "gfx_dx/dx_numbers.sats"
staload "gfx_dx/dx_device.sats"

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

(* A number of the form n / d, which a float holds as nearly as any. *)
fn part(n: int, d: int): float =
    g0float2float_double_float(g0int2float_int_double(n) / g0int2float_int_double(d))

(* ---- Constants ---- *)

fn frame_wrong(): Nat = let
    var c: Register?
    val () = frame_constants(1280, 720, c)
in
    check("the width of the frame", c.[0] = part(1280, 1))
        + check("its height", c.[1] = part(720, 1))
        + check("the rest of its register", c.[2] = part(0, 1) andalso c.[3] = part(0, 1))
end

fn blur_wrong(): Nat = let
    var c: Register?
    val () = blur_constants(1000, 500, 5, c)
in
    check("samples apart, across", c.[0] = part(5, 1000))
        + check("samples apart, down", c.[1] = part(5, 500))
end

(* size, params | radii | border: a register each, in the order of the program's text. *)
fn round_wrong(): Nat = let
    val shape = @{
        w = 90,
        h = 40,
        top_left = 1,
        top_right = 2,
        bottom_right = 3,
        bottom_left = 4,
        border = 5,
        border_color = 0x336699CCu,
        softness = 6
    }: RoundRect
    var c: RoundRegisters?
    val () = round_constants(shape, c)
in
    check("the size", c.[0] = part(90, 1) andalso c.[1] = part(40, 1))
        + check("the width of the border", c.[2] = part(5, 1))
        + check("the softness", c.[3] = part(6, 1))
        + check("the upper corners", c.[4] = part(1, 1) andalso c.[5] = part(2, 1))
        + check(
            "the lower corners, the right one first",
            c.[6] = part(3, 1) andalso c.[7] = part(4, 1)
        )
        + check("red and green", c.[8] = part(0x33, 255) andalso c.[9] = part(0x66, 255))
        + check("blue and alpha", c.[10] = part(0x99, 255) andalso c.[11] = part(0xCC, 255))
end

(* ---- The ring ---- *)

fn is_fresh(room: RingRoom): bool =
    case+ room of
    | RingFresh() => true
    | RingBehind() => false

fn placed{u,n:nat | u <= RING_VERTICES; n <= RING_VERTICES}(
    used: int(u),
    count: int(n),
    fresh: bool,
    at: int
): bool = let
    val place = ring_place(used, count)
in
    is_fresh(place.room) = fresh andalso place.at = at
end

fn ring_wrong(): Nat =
    check("behind the ones before", placed(100, 60, false, 100))
        + check("up to the last one", placed(RING_VERTICES - 60, 60, false, RING_VERTICES - 60))
        + check("one too many starts over", placed(RING_VERTICES - 59, 60, true, 0))
        + check("a ring that is full", placed(RING_VERTICES, 3, true, 0))

(* ---- Clips ---- *)

fn clip_wrong(): Nat = let
    val e = clip_edges(@{x = 7, y = 9, width = 30, height = 0})
in
    check("the first column and row", e.left = 7 andalso e.top = 9)
        + check("the ones behind the last", e.right = 37 andalso e.bottom = 9)
end

(* ---- Answers, by the numbers Microsoft documents ---- *)

fn answer_word(answer: DxAnswer): string =
    case+ answer of
    | DxDone() => "done"
    | DxOccluded() => "occluded"
    | DxLost() => "lost"
    | DxFailed() => "failed"

fn answered{r:int}(r: int(r), word: string, reason: string): [x:nat | x <= 1] int(x) =
    check(reason, answer_word(dx_answer(r)) = word andalso dx_reason(r) = reason)

fn answers_wrong(): Nat =
    check("no failure", answer_word(dx_answer(0)) = "done")
        + check("a word more than that", answer_word(dx_answer(1)) = "done")
        + check("nothing of the window is seen", answer_word(dx_answer(142213121)) = "occluded")
        + check("which has no reason", dx_reason(0) = "none")
        + answered(~2005270523, "lost", "device_removed")
        + answered(~2005270522, "lost", "device_hung")
        + answered(~2005270521, "lost", "device_reset")
        + answered(~2005270496, "lost", "driver_error")
        + answered(~2147024882, "failed", "out_of_memory")
        + answered(~2005270527, "failed", "invalid_call")
        + answered(~2147024809, "failed", "invalid_argument")
        + answered(~2005270524, "failed", "unsupported")
        + answered(~1, "failed", "refused")

implement main() = let
    val wrong =
        frame_wrong() + blur_wrong() + round_wrong() + ring_wrong() + clip_wrong() + answers_wrong()
    val live = mem_live()
    val () = println!("event=dx_pure_contracts wrong=", wrong, " live=", live)
in
    if wrong > 0 then 1 else if live = 0 then 0 else 1
end
