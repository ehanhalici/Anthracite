#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "effect/need.sats"
staload "core_runtime/performance.sats"
staload "os/diag.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/document_log.sats"

fun load_ok_log(path: string):<1> void = log_info("DOC", "load_ok", path)

implement doc_loaded_log(path) = let
    val () = performance_note(PERF_DOCUMENT_LOADS, 1)
in
    load_ok_log(path)
end

fun load_failed_log(path: string):<1> void = log_warn("DOC", "load_failed", path)

(* Every rejection is a failed load; an invalid note is named first. *)
fun load_rejected_log(path: string, e: IngressError):<1> void =
    case+ e of
    | IngressBadUtf8() => let
            val () = println!(
                "event=doc_read status=rejected reason=bad_utf8 fallback=note_invalid_utf8 path=",
                path
            )
        in
            load_failed_log(path)
        end
    | IngressIoFailed() => load_failed_log(path)
    | IngressMissing() => load_failed_log(path)
    | IngressTooLarge() => load_failed_log(path)
    | IngressOutOfRange() => load_failed_log(path)
    | IngressMalformed() => load_failed_log(path)

implement doc_load_log(path, load) = let
    val () = performance_note(PERF_DOCUMENT_LOADS, 1)
in
    case+ load of
    | DocLoaded() => let
            val () = load_ok_log(path)
        in
            true
        end
    | DocLoadMissing() => let
            val () = load_failed_log(path)
        in
            false
        end
    | DocLoadRejected(e) => let
            val () = load_rejected_log(path, e)
        in
            false
        end
end

implement embedded_note_log(path, note) =
    case+ note of
    | NoteRead(_) => load_ok_log(path)
    | NoteMissing() => load_failed_log(path)
    | NoteRejected(e) => load_rejected_log(path, e)
