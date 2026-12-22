(* The one walk over a positioned glyph run: the live nodes in order, the pen advanced by each glyph's position.
   A caller supplies only font_run_fold$step (what one glyph does to the accumulator a) and, when the walk may
   stop early, font_run_fold$live. fe, re and xe are the caller's font, renderer and plain values (FontRunNone when it
   has none); extent seeds the pen. *)
datatype FontRunNone =
    FontRunNone

datatype FontRunMore =
      FontRunGo
    | FontRunStop

extern fun{a,f,r,x:vt@ype} font_run_fold$step(
    fe: !f,
    re: !r,
    xe: !x,
    direction: GlyphPositionDirection,
    v: GlyphView,
    origin: FontRunPen,
    acc: a
): a
extern fun{a:vt@ype} font_run_fold$live(acc: !a): FontRunMore

implement{a} font_run_fold$live(acc) = FontRunGo()

fn{} font_run_ready(status: FontRunStatus):<> FontRunMore =
    case+ status of
    | FontRunReady() => FontRunGo()
    | FontRunFace() => FontRunStop()
    | FontRunScale() => FontRunStop()
    | FontRunOverflow() => FontRunStop()
    | FontRunRaster() => FontRunStop()
    | FontRunGraph() => FontRunStop()

fun{a,f,r,x:vt@ype} font_run_fold_from{n:nat} .<n>. (
    left: int(n),
    p: !GlyphPositioned(1),
    fe: !f,
    re: !r,
    xe: !x,
    d: GlyphPositionDirection,
    node: GlyphLinkId,
    pen: FontRunPen,
    acc: a
):<1> a =
    if left = 0 then
        acc
    else let
        val v = glyph_position_query(p, node)
        val next =
            font_run_fold$step<a,f,r,x>(fe, re, xe, d, v, font_run_origin(d, pen, v.position), acc)
    in
        case+ font_run_fold$live<a>(next) of
        | FontRunGo() => font_run_fold_from<a,f,r,x>(
                left - 1,
                p,
                fe,
                re,
                xe,
                d,
                v.links.next,
                font_run_next(d, pen, v.position),
                next
            )
        | FontRunStop() => next
    end

fn{a,f,r,x:vt@ype} font_run_fold(
    p: !GlyphPositioned(1),
    fe: !f,
    re: !r,
    xe: !x,
    extent: FontRunExtent,
    acc: a
):<1> a = let
    val meta = glyph_position_meta(p)
    val d = glyph_position_direction(p)
    (* The live count comes from the run meta; a negative one is rejected visibly, never walked as 0. *)
    val live = meta.live
in
    font_run_fold_from<a,f,r,x>(live, p, fe, re, xe, d, meta.head, font_run_initial(d, extent), acc)
end
