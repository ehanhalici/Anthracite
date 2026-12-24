(* What gfx_dx/dx_answer.dats makes of the answers of Direct3D, by the numbers its headers have for them. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "gfx_dx/dx_device.sats"
staload "gfx_dx/dx_header_airlock.sats"

fn answer_word(answer: DxAnswer): string =
    case+ answer of
    | DxDone() => "done"
    | DxOccluded() => "occluded"
    | DxLost() => "lost"
    | DxFailed() => "failed"

(* One answer that is taken for another, named. *)
fn answer_wrong{r:int}(r: int(r), word: string, reason: string): Nat =
    if answer_word(dx_answer(r)) = word andalso dx_reason(r) = reason then
        0
    else let
        val () = println!("event=answer status=wrong number=", r, " wanted=", reason)
    in
        1
    end

implement main() = let
    val wrong =
        answer_wrong(HEADER_OCCLUDED, "occluded", "none")
            + answer_wrong(HEADER_DEVICE_REMOVED, "lost", "device_removed")
            + answer_wrong(HEADER_DEVICE_HUNG, "lost", "device_hung")
            + answer_wrong(HEADER_DEVICE_RESET, "lost", "device_reset")
            + answer_wrong(HEADER_DRIVER_ERROR, "lost", "driver_error")
            + answer_wrong(HEADER_OUT_OF_MEMORY, "failed", "out_of_memory")
            + answer_wrong(HEADER_INVALID_CALL, "failed", "invalid_call")
            + answer_wrong(HEADER_INVALID_ARGUMENT, "failed", "invalid_argument")
            + answer_wrong(HEADER_UNSUPPORTED, "failed", "unsupported")
    val () = println!("event=dx_header_contracts wrong=", wrong)
in
    if wrong > 0 then 1 else 0
end
