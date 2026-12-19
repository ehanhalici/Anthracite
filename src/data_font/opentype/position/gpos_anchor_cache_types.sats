staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/private/ot_filled_table.sats"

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
