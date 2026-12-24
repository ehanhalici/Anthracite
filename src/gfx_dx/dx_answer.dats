#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "gfx_dx/dx_device.sats"

(* What a call says of itself (an HRESULT): 0 or more is no failure. These are the ones told apart, held against the
   headers by tests/gfx_dx/dx_header_contracts.dats. *)
macdef DX_OCCLUDED = 142213121
macdef DX_OUT_OF_MEMORY = ~2147024882
macdef DX_INVALID_ARGUMENT = ~2147024809
macdef DX_INVALID_CALL = ~2005270527
macdef DX_UNSUPPORTED = ~2005270524
macdef DX_DEVICE_REMOVED = ~2005270523
macdef DX_DEVICE_HUNG = ~2005270522
macdef DX_DEVICE_RESET = ~2005270521
macdef DX_DRIVER_ERROR = ~2005270496

fn is_lost{r:int}(r: int(r)):<> bool =
    r = DX_DEVICE_REMOVED
        orelse r = DX_DEVICE_HUNG
        orelse r = DX_DEVICE_RESET
        orelse r = DX_DRIVER_ERROR

implement dx_answer(r) =
    if r = DX_OCCLUDED then
        DxOccluded()
    else if r >= 0 then
        DxDone()
    else if is_lost(r) then
        DxLost()
    else
        DxFailed()

implement dx_reason(r) =
    if r >= 0 then
        "none"
    else if r = DX_DEVICE_REMOVED then
        "device_removed"
    else if r = DX_DEVICE_HUNG then
        "device_hung"
    else if r = DX_DEVICE_RESET then
        "device_reset"
    else if r = DX_DRIVER_ERROR then
        "driver_error"
    else if r = DX_OUT_OF_MEMORY then
        "out_of_memory"
    else if r = DX_INVALID_CALL then
        "invalid_call"
    else if r = DX_INVALID_ARGUMENT then
        "invalid_argument"
    else if r = DX_UNSUPPORTED then
        "unsupported"
    else
        "refused"
