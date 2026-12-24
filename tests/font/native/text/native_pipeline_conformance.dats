#include "font/native/text/native_pipeline_test.hats"
#include "./../../../support/test_compare.hats"
staload "os/files.sats"
staload "os/process.sats"
#include "support/test_files.hats"
staload "os/cstr.sats"
#include "support/test_asset_files.hats"

fun note(assets: !NativeTextAssets, latin: !SfntFace, arabic: !SfntFace): int =
    if ieq(argument_count(), 6) then
        pipeline_note_cases(assets, latin, arabic, argument_at(5))
    else
        0

fun faces(assets: !NativeTextAssets, latin: !SfntFace): int =
    case+ sfnt_open_read(text_file_read(argument_at(4))) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(arabic) => let
            val errors = pipeline_shape_cases(assets, latin, arabic)
            val checked = note(assets, latin, arabic)
            val () = sfnt_dispose(arabic)
        in
            errors + checked
        end

fun loaded(assets: !NativeTextAssets): int =
    case+ sfnt_open_read(text_file_read(argument_at(3))) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(latin) => let
            val errors = faces(assets, latin)
            val () = sfnt_dispose(latin)
        in
            errors
        end

fun cases(): int =
    if ine(argument_count(), 5) andalso ine(argument_count(), 6) then
        1
    else
        case+ native_text_assets_open(@{generated = argument_at(1), source = argument_at(2)}) of
        | ~NativeAssetsRejected(e) => 1
        | ~NativeAssetsAccepted(assets) => let
                val ranges = pipeline_range_cases(assets)
                and contexts = pipeline_context_cases(assets)
                and shapes = loaded(assets)
                val coverage = pipeline_coverage_cases(assets)
                val () = println!(
                    "event=native_pipeline ranges=",
                    ranges,
                    " contexts=",
                    contexts,
                    " shapes=",
                    shapes,
                    " coverage=",
                    coverage
                )
                val () = native_text_assets_dispose(assets)
            in
                ranges + contexts + shapes + coverage
            end

fun ownership(before: int): int = if ieq(before, mem_live()) then 0 else 1

implement main0() = let
    val before = mem_live()
    val errors = cases()
    val owned = ownership(before)
    val () = println!("event=native_pipeline_result errors=", errors, " buf_errors=", owned)
in
    if igt((errors + (owned)), 0) then exit(1) else ()
end
