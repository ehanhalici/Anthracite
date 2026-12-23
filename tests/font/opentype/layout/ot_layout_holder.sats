staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* Test holder of a layout table: the table of the library is bound to the first m bytes of the image it was
   parsed from; the test keeps that image length beside it and compares it once per call. *)
datavtype OtLayoutTable(kind:int,phase:int) =
    {m,f:nat} OtLayoutStructure(kind, 0) of (int(m), OtLayoutTableAt(kind, m, f))

datavtype OtLayoutRead(kind:int) =
      LayoutAccepted(kind) of OtLayoutTable(kind, 0)
    | LayoutRejected(kind) of OtError
