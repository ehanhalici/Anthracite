staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* Font units and device pixels are distinct quantities. Variation references
   stay explicit until an ItemVariationStore owner resolves them. *)
datatype OtValueField =
      ValueXPlace
    | ValueYPlace
    | ValueXAdvance
    | ValueYAdvance
    | ValueXPlaceDevice
    | ValueYPlaceDevice
    | ValueXAdvanceDevice
    | ValueYAdvanceDevice

(* A signed 16-bit value (a font-unit coordinate: a design value read from a record). *)
typedef OtS16 = [s:int | ~32768 <= s; s <= 32767] int(s)

(* A pixel adjustment of a device table: each entry is a 2, 4 or 8 bit signed field. *)
typedef OtPixels = [d:int | ~128 <= d; d <= 127] int(d)

(* Byte offset of a field inside a value record (at most 16), or ~1 when the format omits the field. *)
typedef OtFieldOffset = [o:int | o >= ~1; o <= 16] int(o)

(* The same offset inside a record of z bytes: absent, or the two bytes of a word inside the record. *)
stadef OT_FIELD_IN(o:int,z:int) = o >= ~1 && o <= 16 && (o == ~1 || o + 2 <= z)
typedef OtFieldOffsetIn(z:int) = [o:int | OT_FIELD_IN(o,z)] int(o)

(* A value-record format: its size is the two bytes of every field it includes, so each field lies
   inside the record of that size (a fact of the type; ot_value_format builds nothing else). *)
typedef OtValueFormatOf(z:int) = @{
    size = int(z),
    xp = OtFieldOffsetIn(z),
    yp = OtFieldOffsetIn(z),
    xa = OtFieldOffsetIn(z),
    ya = OtFieldOffsetIn(z),
    xd = OtFieldOffsetIn(z),
    yd = OtFieldOffsetIn(z),
    xad = OtFieldOffsetIn(z),
    yad = OtFieldOffsetIn(z)
}

typedef OtValueFormat = [z:nat | z <= 16] OtValueFormatOf(z)

datavtype OtValueFormatRead =
      ValueFormatAccepted of OtValueFormat
    | ValueFormatRejected

datatype OtAdjustmentKind =
      AdjustmentAbsent
    | AdjustmentDevice
    | AdjustmentVariation

typedef OtAdjustment = @{
    kind = OtAdjustmentKind,
    device = OtDeviceInfo,
    outer = natLte(65535),
    inner = natLte(65535)
}

datavtype OtAdjustmentRead =
      AdjustmentAccepted of OtAdjustment
    | AdjustmentRejected of OtError

(* PixelOutside: the image read with does not hold the device table's word. *)
datatype OtPixelKind =
      PixelResolved
    | PixelVariation
    | PixelOutside

typedef OtPixelSample = @{
    kind = OtPixelKind,
    pixels = OtPixels,
    outer = natLte(65535),
    inner = natLte(65535)
}

typedef OtVector = @{
    xPlace = OtS16,
    yPlace = OtS16,
    xAdvance = OtS16,
    yAdvance = OtS16
}

typedef OtValueInfo = @{
    units = OtVector,
    xPlace = OtAdjustment,
    yPlace = OtAdjustment,
    xAdvance = OtAdjustment,
    yAdvance = OtAdjustment
}

datavtype OtValueRead =
      ValueAccepted of OtValueInfo
    | ValueRejected of OtError

typedef OtValueSample = @{
    units = OtVector,
    xPlace = OtPixelSample,
    yPlace = OtPixelSample,
    xAdvance = OtPixelSample,
    yAdvance = OtPixelSample
}

datatype OtAnchorKind =
      AnchorCoordinates
    | AnchorContour
    | AnchorDevices

typedef OtAnchorInfo = @{
    kind = OtAnchorKind,
    x = OtS16,
    y = OtS16,
    point = natLte(65535),
    dx = OtAdjustment,
    dy = OtAdjustment
}

datavtype OtAnchorRead =
      AnchorAccepted of OtAnchorInfo
    | AnchorRejected of OtError
