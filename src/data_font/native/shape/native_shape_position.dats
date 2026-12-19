#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn rejected(p: GlyphPositioned(0), status: GlyphPositionStatus):<1> NativeShapeRead = let
    val () = glyph_position_dispose(p)
    var e: NativeShapeError = native_shape_error(NativeShapePositioning())
    val () = e.position := status
in
    NativeShapeRejected(e)
end

fn finished(plan: !NativeShapePlan, p: GlyphPositioned(0)):<1> NativeShapeRead = let
    val+ NativeShapePlan(sub, pos, info) = plan
in
    case+ glyph_position_finish(p, native_shape_direction(info.request)) of
    | ~PositionFinished(result) => NativeShapeAccepted(result)
    | ~PositionUnfinished(p, status) => rejected(p, status)
end

fn frozen{k:nat}(
    md: !GlyphMetadataOf(k),
    plan: !NativeShapePlan,
    p: GlyphPositioned(0)
):<1> NativeShapeRead =
    case+ native_shape_clear_advances(md, p) of
    | ~NativeShapeClearDone(cleared) => finished(plan, cleared)
    | ~NativeShapeClearBroken(broken) => rejected(broken, PositionReference())

fn positioned{nb,m,k:nat | k <= m; m <= nb}(
    b: !BufN(nb),
    md: !GlyphMetadataOf(k),
    pos: !NativePositioningOf(m),
    plan: !NativeShapePlan,
    p: GlyphPositioned(0)
):<1> NativeShapeRead = let
    val+ ~PositionStageResult(p, status, applied, matches) =
        native_shape_position(b, md, pos, plan, p)
in
    if glyph_position_ready(status) then
        frozen(md, plan, p)
    else
        rejected(p, status)
end

implement native_shape_positioned(b, info, md, pos, plan, run, scale) =
    case+ glyph_position_initialize_bytes(
        b,
        info,
        glyph_run_position(run),
        scale.xPpem,
        scale.yPpem
    ) of
    | ~PositionInitialized(p) => positioned(b, md, pos, plan, p)
    | ~PositionRejected(run, status) => let
            val () = glyph_run_dispose(run)
            var e: NativeShapeError = native_shape_error(NativeShapePositioning())
            val () = e.position := status
        in
            NativeShapeRejected(e)
        end
