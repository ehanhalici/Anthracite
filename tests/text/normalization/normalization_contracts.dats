#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_text/normalization/normalization_types.sats"
staload "text/normalization/normalization_contracts.sats"
staload "data_text/normalization/normalization_load.sats"
staload "data_text/normalization/normalization_data.sats"

fun run_loaded(data: !NormalizationData): int = let
    val before = mem_live()
    val source = normalization_source_contracts()
    val provenance = normalization_provenance_contracts(data)
    val blob = normalization_blob_contracts(argument_at(1))
    val balanced = ieq(before, mem_live())
    val dense: int = if normalization_dense_match(data) then 0 else 1
    val () = print!(
        "event=normalization_contracts source_errors=",
        source,
        " provenance_errors=",
        provenance,
        " blob_errors=",
        blob,
        " balanced=",
        balanced
    )
    val () = print_string(" dense_errors=")
    val () = print_int(dense)
    val () = print_newline()
in
    g0int_add(dense, g0int_add(source, g0int_add(provenance, g0int_add(blob, test_miss(balanced)))))
end

fun run(): int =
    case+ normalization_load(text_file_read(argument_at(1))) of
    | ~NormalizationRejected(error) => 1
    | ~NormalizationLoaded(data) => let
            val errors = run_loaded(data)
            val () = normalization_dispose(data)
        in
            errors
        end

implement main0() =
    if ine(argument_count(), 2) then
        exit(2)
    else if igt(run(), 0) then
        exit(1)
    else
        ()
