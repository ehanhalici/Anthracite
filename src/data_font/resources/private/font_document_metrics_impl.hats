(* A face metric in pixels, rounded up: a metric of at most 32768 font units times the size
   (<= FONT_PX_MAX) plus units - 1 (< 16384) is at most 3162111, and the quotient is no larger. A
   negative metric is logged and read as 0. *)
fun document_scaled{v:int | ~32768 <= v; v <= 32768}(
    value: int(v),
    px: FontPx,
    units: SfntFaceUnits
): [h:nat | h <= 3162111] int(h) =
    if value < 0 then let
        val () = println!(
            "event=font_document_metrics status=rejected reason=negative_face_metric value=",
            value
        )
    in
        0
    end else let
        val (pf | numer) = arith_mul_bounded{32768,FONT_PX_MAX}(value, px)
        prval () = arith_mul_nat_bound{32768,FONT_PX_MAX}(pf)
    in
        quotient(numer + units - 1, units)
    end

fun document_face(info: SfntMetadata, px: FontPx): FontDocumentMetrics =
    if not(info.present) then
        @{ascent = 0, descent = 0, height = 0}
    else let
        val face = info.info
        val a = document_scaled(face.ascender, px, face.units)
        val d = document_scaled(~face.descender, px, face.units)
        val gap = document_scaled(face.line_gap, px, face.units)
    in
        @{ascent = a, descent = d, height = a + d + gap}
    end

fun document_base(p: FontDocumentMetrics, asc: PxNat, height: PxNat): FontDocumentMetrics =
    if p.height > 0 then
        p
    else
    (* clamp: the descent below the ascent is empty when the line height does not pass it *)
    @{ascent = asc, descent = max(0, height - asc), height = height}

implement font_document_metrics(f) =
    case+ f of
    | @FONT(s) => let
            val p = document_face(s.info, s.px)
            val a = document_face(s.fb_info, s.px)
            val base = document_base(p, s.asc_px, s.line_h)
            val ascent = max(base.ascent, a.ascent)
            val descent = max(base.descent, a.descent)
            val height = max(ascent + descent, max(base.height, a.height))
            prval () = fold@(f)
        in
            @{ascent = ascent, descent = descent, height = height}
        end
