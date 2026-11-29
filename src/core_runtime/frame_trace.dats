#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "core_runtime/frame_trace.sats"

implement frame_trace(on, started, finished) =
    if on then
        println!("event=frame_present elapsed_ns=", finished - started)
    else
        ()
