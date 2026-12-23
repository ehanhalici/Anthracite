staload "foundation/arith.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "core_render/render.sats"

(* The index names the status, so a step says which of them it can answer and a caller matches only those. *)
datatype FontRunStatusOf(k:int) =
      FontRunReady(0)
    | FontRunFace(1)
    | FontRunScale(2)
    | FontRunOverflow(3)
    | FontRunRaster(4)
    | FontRunGraph(5)

typedef FontRunStatus = [k:int] FontRunStatusOf(k)
(* A run bound to the Font it is drawn with: its face is the one it was shaped with, at its size. *)
typedef FontRunBound = [k:nat | k <= 2] FontRunStatusOf(k)
(* A layout checked against the Font: every run bound, or one of them missing (FontRunGraph). *)
typedef FontRunChecked = [k:nat | k <= 2 || k == 5] FontRunStatusOf(k)
(* A run measured: its advance fits, leaves the int range, or its links are broken. *)
typedef FontRunMeasured = [k:nat | k == 0 || k == 3 || k == 5] FontRunStatusOf(k)

(* A place of the pen of a run, in 26.6: at most 2^30 either way of its start, 2^24 pixels. A part of
   a line is never wider (FontSpanAdvance), and two such places still add inside an int. *)
stadef RUN_PEN_MAX = 1073741824
typedef RunPen = [v:int | ~RUN_PEN_MAX <= v; v <= RUN_PEN_MAX] int(v)

(* The measure refuses a run whose pen leaves RunPen (FontRunOverflow). *)
typedef FontRunExtent = @{
    status = FontRunMeasured,
    xAdvance = RunPen,
    yAdvance = RunPen
}

typedef FontRunBinding = @{
    face = FontGlyphFace,
    font = FaceIdRead
}

(* Frozen, scaled runs only. Coordinates/advances in the result are 26.6;
   x/baseline are device pixels. The caller keeps the exact face bytes fixed
   between shaping and drawing; font is that caller's face registry ID.
   No cmap lookup, extra kerning, normalization, BiDi or shaping occurs here. *)
fun font_run_measure(positioned: !GlyphPositioned(1)):<1> FontRunExtent
