staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"

(* n boundary slots (scalar count + 1) in each of the two columns, allocated once: a slot below n is a proven index,
   and n is a size (n <= SZ_MAX), so a slot index plus one needs no overflow test. *)
datavtype NativeTextContextsOf(n:int) =
    {n:pos | n <= SZ_MAX} NativeTextContexts(n) of (
        arrayptr(ArabicBoundary, n),
        arrayptr(ArabicBoundary, n),
        int(n)
    )

vtypedef NativeTextContexts = [n:pos] NativeTextContextsOf(n)

datatype NativeContextFailure =
    ContextCapacity

datavtype NativeContextRead =
      NativeContextAccepted of NativeTextContexts
    | NativeContextRejected of NativeContextFailure
