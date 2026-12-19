(* Test probes over an analysis: an index that is data is compared with the scalar count first; outside it
   the probe answers a value no expectation contains (-99 / false), so the test reports a failure.
   Include after the analysis interface. *)
fun probe_analysis_level{n:nat}(a: !NativeTextAnalysisOf(n), index: int): int = let
    val c = native_text_analysis_count(a)
    val k = airlock_int(index)
in
    if k < 0 then
        ~99
    else if k >= c then
        ~99
    else
        native_text_analysis_level(a, k)
end

(* The script of an index that is data: native_text_analysis_script answers 0 outside the stored
   codes, as the plain face did before. *)
fun probe_analysis_script(a: !NativeTextAnalysis, index: int): ScriptCode =
    native_text_analysis_script(a, airlock_int(index))

fun probe_mandatory{n:nat}(a: !NativeTextAnalysisOf(n), index: int): bool = let
    val c = native_text_analysis_count(a)
    val k = airlock_int(index)
in
    if k < 0 then
        false
    else if k > c then
        false
    else (
        case+ native_text_analysis_break(a, k) of
        | BreakMandatory() => true
        | BreakOptional() => false
        | BreakForbidden() => false
    )
end
