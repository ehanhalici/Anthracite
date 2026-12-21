staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

typedef OtConditionFormat1 = @{
    axisIndex = natLte(65535),
    filterMin = [v:int | ~32768 <= v; v <= 32767] int(v),
    filterMax = [v:int | ~32768 <= v; v <= 32767] int(v)
}

typedef OtConditionSetInfo = @{
    span = OtSpan,
    count = natLte(65535)
}

typedef OtFeatureSubstRecord = @{
    featureIndex = natLte(65535),
    alternate = OtChild
}

typedef OtFeatureTableSubstInfo = @{
    span = OtSpan,
    count = natLte(65535)
}

typedef OtFeatureVariationRecord = @{
    conditionSet = OtChild,
    substTable = OtChild
}

typedef OtFeatureVariationsInfo = [n:nat] @{
    span = OtSpan,
    count = int(n)
}

datavtype OtFeatureVariationsRead =
    | FeatureVariationsAccepted of OtFeatureVariationsInfo
    | FeatureVariationsRejected of OtError

(* The answer of a condition set over the coordinates: it holds, it does not, or it is not a
   well-formed set (an offset outside its table). A validated font has no malformed set; the
   query that meets one skips the record. *)
datatype OtConditionVerdict =
      ConditionHolds
    | ConditionFails
    | ConditionMalformed
