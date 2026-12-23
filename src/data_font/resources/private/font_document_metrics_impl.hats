stadef FACE_METRIC_MAX = 3162111
stadef FACE_METRICS_MAX = 6324222

(* A face metric in pixels, rounded up: a metric of at most 32768 font units times the size
   (<= FONT_PX_MAX) plus units - 1 (< 16384) is at most 3162111, and the quotient is no larger. A
   negative metric is reported and read as 0. *)
fun document_scaled{v:int | ~32768 <= v; v <= 32768}(
    reports: &WorkReports >> WorkReports,
    value: int(v),
    px: FontPx,
    units: SfntFaceUnits
):<1> [h:nat | h <= FACE_METRIC_MAX] int(h) =
    if value < 0 then let
        val () = report_put(reports, ReportFaceMetric(value))
    in
        0
    end else let
        val (pf | numer) = arith_mul_bounded{32768,FONT_PX_MAX}(value, px)
        prval () = arith_mul_nat_bound{32768,FONT_PX_MAX}(pf)
    in
        quotient(numer + units - 1, units)
    end

(* The metrics of one face, or the line metrics where no face is read: the ascent and the descent
   are at most m each and at most s together. *)
typedef DocumentFace(m:int,s:int) = [a,d,h:nat | a <= m; d <= m; a + d <= s; h <= PX_MAX] @{
    ascent = int(a),
    descent = int(d),
    height = int(h)
}

fun document_face(
    reports: &WorkReports >> WorkReports,
    info: SfntMetadata,
    px: FontPx
):<1> DocumentFace(FACE_METRIC_MAX, FACE_METRICS_MAX) =
    if not(info.present) then
        @{ascent = 0, descent = 0, height = 0}
    else let
        val face = info.info
        val a = document_scaled(reports, face.ascender, px, face.units)
        val d = document_scaled(reports, ~face.descender, px, face.units)
        val gap = document_scaled(reports, face.line_gap, px, face.units)
    in
        @{ascent = a, descent = d, height = a + d + gap}
    end

fun document_base(
    p: DocumentFace(FACE_METRIC_MAX, FACE_METRICS_MAX),
    asc: PxNat,
    height: PxNat
):<!ntm> DocumentFace(PX_MAX, PX_MAX) =
    if p.height > 0 then
        p
    else
    (* clamp: the descent below the ascent is empty when the line height does not pass it *)
    @{ascent = asc, descent = max(0, height - asc), height = height}

implement font_document_metrics(f) =
    case+ f of
    | @FONT(s) => let
            val p = document_face(s.reports, s.info, s.px)
            val @{ascent = fa, descent = fd, height = fh} =
                document_face(s.reports, s.fb_info, s.px)
            val @{ascent = ba, descent = bd, height = bh} = document_base(p, s.asc_px, s.line_h)
            val ascent = max(ba, fa)
            val descent = max(bd, fd)
            val height = max(ascent + descent, max(bh, fh))
            prval () = fold@(f)
        in
            @{ascent = ascent, descent = descent, height = height}
        end
