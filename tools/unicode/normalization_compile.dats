#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_source.sats"
staload "data_text/normalization/normalization_graph.sats"
staload "data_text/normalization/normalization_graph_build.sats"
staload "data_text/normalization/normalization_exclusions.sats"
staload "data_text/normalization/normalization_writer.sats"

(* The encoded table reaches the output file atomically (the generator, not the parser, writes). *)
fun write_encoded(bytes: Option_vt(Buf), path: string): bool =
    case+ bytes of
    | ~None_vt() => false
    | ~Some_vt(b) => let
            val n = buf_len(b)
            val written = fs_write_buf(path, b, n)
            val () = buf_free(b)
        in
            written = 1
        end

fun exclusions(draft: !NormalizationDraft): bool =
    case+ text_file_read(argument_at(2)) of
    | ~TextFileError(code) => false
    | ~TextFile(source) => let
            val valid = normalization_draft_exclude(draft, source)
            val () = buf_free(source)
        in
            valid
        end

fun compile_draft(draft: !NormalizationDraft): bool = let
    val acyclic = normalization_draft_graph(draft)
    val excluded = acyclic andalso exclusions(draft)
in
    excluded andalso write_encoded(normalization_draft_encode(draft), argument_at(3))
end

fun compile_source(source: !Buf): bool =
    case+ normalization_source(source) of
    | ~DraftRejected(error) => false
    | ~DraftLoaded(draft) => let
            val valid = compile_draft(draft)
            val () = normalization_draft_dispose(draft)
        in
            valid
        end

fun run(): bool =
    case+ text_file_read(argument_at(1)) of
    | ~TextFileError(code) => false
    | ~TextFile(source) => let
            val valid = compile_source(source)
            val () = buf_free(source)
        in
            valid
        end

implement main0() =
    if argument_count() <> 4 then
        exit(2)
    else if run() then
        ()
    else
        exit(1)
