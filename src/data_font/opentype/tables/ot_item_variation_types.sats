staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

typedef OtRegionAxisCoords = @{
    startCoord = int,
    peakCoord = int,
    endCoord = int
}

(* The counts of a parsed list are uint16 fields (a parse never stores another). *)
typedef OtVariationRegionList = @{
    span = OtSpan,
    axisCount = natLte(65535),
    regionCount = natLte(65535)
}

typedef OtItemVarDataInfo = @{
    span = OtSpan,
    itemCount = int,
    wordDeltaCount = int,
    regionCount = int
}

typedef OtItemVarStoreInfo = @{
    span = OtSpan,
    regions = OtVariationRegionList,
    dataCount = natLte(65535)
}

datavtype OtItemVarStoreRead =
    | ItemVarStoreAccepted of OtItemVarStoreInfo
    | ItemVarStoreRejected of OtError
