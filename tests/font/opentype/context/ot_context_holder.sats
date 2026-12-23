staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"

(* Test holder of a bound context program: the program of the library is bound to the image it was parsed
   from; the test keeps that image length and the limits of the parse beside it and compares the length once
   per query. *)
datavtype OtContextProgram(kind:int) =
    {m:nat} OtContextProgram(kind) of (int(m), OtContextLimits, OtContextProgramOf(kind, m))

datavtype OtContextRead(kind:int) =
      ContextAccepted(kind) of OtContextProgram(kind)
    | ContextRejected(kind) of OtError
