staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/private/ot_filled_table.sats"

(* The anchor slots the work budget holds: OT_WORK_BUDGET bytes of 112-byte slots (the layout of
   OtAnchorSlot, which gpos_anchor_cases tests against the budget), an exact quotient. *)
stadef OT_ANCHOR_SLOTS_MAX = 2396745

macdef OT_ANCHOR_SLOTS_LIMIT = 2396745

datatype OtAnchorPresence =
      AnchorOptional
    | AnchorRequired

datatype OtAnchorSlotKind =
      AnchorMissing
    | AnchorPresent

typedef OtAnchorSlot = @{
    kind = OtAnchorSlotKind,
    anchor = OtAnchorInfo
}

datavtype OtAnchorSlotRead =
      AnchorSlotAccepted of OtAnchorSlot
    | AnchorSlotRejected of OtError

vtypedef OtAnchorCache(n:int,i:int) = OtFilledTable(OtAnchorSlot, n, i)

datavtype OtAnchorCacheRead =
    | {n:nat} AnchorCacheAccepted of OtAnchorCache(n, n)
    | AnchorCacheRejected of OtError
