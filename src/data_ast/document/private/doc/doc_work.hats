(* The document's own work and reports (doc_work.sats). *)
implement doc_count(d, k) =
    case+ d of
    | @DOC(s) => let
            val () = s.tally := work_tally_count(s.tally, k)
        in
            fold@(d)
        end

implement doc_count_amount(d, k, amount) =
    case+ d of
    | @DOC(s) => let
            val () = s.tally := work_tally_add(s.tally, k, amount)
        in
            fold@(d)
        end

implement doc_report(d, x) =
    case+ d of
    | @DOC(s) => let
            val () = work_reports_add(s.reports, x)
        in
            fold@(d)
        end

implement doc_work_take(d) =
    case+ d of
    | @DOC(s) => let
            val work = @{tally = s.tally, reports = s.reports}
            val () = s.tally := work_tally_zero()
            val () = s.reports := WorkReportsNil()
        in
            fold@(d);
            work
        end

(* A value of the document's own tables, or one it was handed, that is none of its field. *)
fun stored_rejected{n,t:nat}{v:int | v >= ~SZ_MAX}(
    d: !DocOf(n, t),
    reason: string,
    what: string,
    v: int(v)
):<!ntm,!wrt> void = doc_report(d, ReportStoredValue(reason, what, v))
