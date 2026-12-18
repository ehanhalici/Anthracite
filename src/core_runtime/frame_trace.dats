#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "flag.sats"
staload "foundation/instant.sats"
staload "core_runtime/frame_trace.sats"
#include "foundation/doc_pixel_ops.hats"

implement frame_trace(on, started, finished) =
    case+ on of
    | On() => println!("event=frame_present elapsed_ns=", finished - started)
    | Off() => ()
