staload "foundation/arith.sats"
staload "data_font/glyph/run/glyph_run_types.sats"

(* How a step of the positioning ended: ready, or why it was refused. The index says which of the two
   a value is, so a refusal cannot hold the ready status. *)
datatype GlyphPositionStatusOf(bool) =
    | PositionReady(true)
    | PositionDomain(false)
    | PositionReference(false)
    | PositionCapacity(false)
    | PositionOverflow(false)
    | PositionVariation(false)
    (* a word of a validated table lies outside the image *)
    | PositionDevice(false)
    | PositionContextSet(false)
    | PositionContextRule(false)
    | PositionContextAction(false)

typedef GlyphPositionStatus = [b:bool] GlyphPositionStatusOf(b)
typedef GlyphPositionRefusal = GlyphPositionStatusOf(false)

(* The scale of a run as its readers outside the pass take it: 0 stands for no scale. *)
typedef GlyphScale = @{
    units = natLte(16384),
    xPpem = natLte(65535),
    yPpem = natLte(65535)
}

(* The scale a positioning pass works with: units per em as the head table allows them (sfnt.sats) and
   both sizes a uint16, not 0. glyph_position_initialize_bytes is where the sizes are checked, so a
   coordinate is scaled with no test of its own. *)
typedef GlyphUnits = [u:int | 16 <= u; u <= 16384] int(u)
typedef GlyphPpem = [p:int | 1 <= p; p <= 65535] int(p)

typedef GlyphScaleIn = @{
    units = GlyphUnits,
    xPpem = GlyphPpem,
    yPpem = GlyphPpem
}

(* What is scaled into a coordinate: a design value in font units (an int16 word, a uint16 advance
   or the difference of two int16 anchors) and the pixels of its device table (a signed byte, or the
   difference of two). *)
typedef GlyphDesign = [d:int | ~65535 <= d; d <= 65535] int(d)
typedef GlyphDevicePixels = [p:int | ~255 <= p; p <= 255] int(p)

(* The sum of one coordinate per node a walk has passed (advances, offsets): a walk visits at most
   the SZ_MAX live nodes, k of them still left, so the sum stays within (SZ_MAX - k) * 2^29 either
   way, below 2^59 even at its end. *)
stadef GLYPH_WALK_SUM(k:int) = (SZ_MAX - k) * GLYPH_COORD_MAX
typedef GlyphWalkSum(k:int) = [t:int | ~GLYPH_WALK_SUM(k) <= t; t <= GLYPH_WALK_SUM(k)] llint(t)

typedef GlyphCoordinate = @{
    status = GlyphPositionStatus,
    value = GlyphCoord
}

typedef GlyphPositionChange = @{
    status = GlyphPositionStatus,
    value = GlyphPosition
}

(* The result of a walk over the node list: its status and, when the status is ready, the number of nodes the
   pass matched. A walk that fails reports 0 matches. *)
typedef GlyphPositionWalk = @{
    status = GlyphPositionStatus,
    matches = Sz
}

datatype GlyphPositionDirection =
      PositionLTR
    | PositionRTL

datavtype GlyphPositioned(phase:int) =
    | PositionAccumulating(0) of (GlyphRun(2), GlyphScaleIn)
    | PositionFrozen(1) of (GlyphRun(3), GlyphScaleIn, GlyphPositionDirection)

datavtype GlyphPositionRead =
      PositionInitialized of GlyphPositioned(0)
    | PositionRejected of (GlyphRun(2), GlyphPositionRefusal)

datavtype GlyphPositionFinished =
      PositionFinished of GlyphPositioned(1)
    | PositionUnfinished of (GlyphPositioned(0), GlyphPositionRefusal)

datavtype GlyphPositionCache(int) =
    {n:nat}{l:addr} GlyphPositionCache(n) of (arrayptr(GlyphPosition, l, n), int(n))
