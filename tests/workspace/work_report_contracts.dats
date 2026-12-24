(* The texts of the faults a face's tables are refused for and of the lookups left out of its shaping: the
   reports are printed in the order they were made, one line each; a count of
   inert lookups prints its line that many times. The lines are compared with
   tests/contracts/work_report_lines.txt by expect_work_report_lines.cmake. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"

fun fault{n:nat}(xs: WorkReportList(n), fault: TableFault): WorkReportList(n + 1) =
    WorkReportsCons(ReportTableFault(fault), xs)

implement main0() = let
    val xs = WorkReportsNil()
    val xs = fault(xs, FaultShapeImage())
    val xs = fault(xs, FaultDevice())
    val xs = fault(xs, FaultContextSet())
    val xs = fault(xs, FaultContextRule())
    val xs = fault(xs, FaultContextAction())
    val xs = fault(xs, FaultSequence())
    val xs = fault(xs, FaultLigatureTable())
    val xs = fault(xs, FaultLigatureOffset())
    val xs = fault(xs, FaultLigatureRule())
    val xs = WorkReportsCons(ReportFaceTableDropped(FaceTableGdef(), 1), xs)
    val xs = WorkReportsCons(ReportFaceTableDropped(FaceTableGsub(), 2), xs)
    val xs = WorkReportsCons(ReportFaceTableDropped(FaceTableGpos(), 9), xs)
    val xs = WorkReportsCons(ReportInertLookups(0), xs)
    val xs = WorkReportsCons(ReportInertLookups(2), xs)
in
    work_reports_print(work_reports_in_order(xs))
end
