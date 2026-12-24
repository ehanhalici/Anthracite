#include "data_font/private/native_text_analysis_internal.hats"
#include "./../../../support/test_compare.hats"
#include "font/native/text/native_probe.hats"
staload "foundation/arith.sats"
staload "font/native/text/native_text_item_cases.sats"
#include "support/test_asset_files.hats"
#include "./../../../support/test_scalar_text.hats"

fun copy{c,n,i:nat} .<n>. (left: int(n), text: string, b: !BufN(c), index: int(i)): void =
    if left = 0 then
        ()
    else if index < bufn_capacity(b) then let
        val () = bufn_set(b, index, cstr_byte(text, index))
    in
        copy(left - 1, text, b, index + 1)
    end else
        ()

fun bytes(text: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val size = (
        case+ strlen_of(text) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(size, 1))
in
    let
        val () = copy(size, text, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, size)
    in
        b
    end
end

fun grapheme_is(a: !NativeTextAnalysis, index: int, want: bool): bool = let
    val k = airlock_int(index)
in
    if k < 0 then
        false
    else if k > native_text_analysis_count(a) then
        false
    else let
        val flag = native_text_analysis_grapheme_at(a, k)
    in
        if want then flag else not(flag)
    end
end

fun mixed_ok{n:nat}(a: !NativeTextAnalysisOf(n), latin: ScriptCode, arabic: ScriptCode): bool =
    ieq(native_text_analysis_count(a), 10)
        andalso ieq(latin.code, 1281455214)
        andalso ieq(arabic.code, 1098015074)
        andalso ieq(probe_analysis_level(a, 0), 0)
        andalso ieq(probe_analysis_level(a, 7), 1)
        andalso grapheme_is(a, 8, false)
        andalso probe_mandatory(a, 10)

fun mixed(assets: !NativeTextAssets): int = let
    val source = bytes("Türkçe بَب")
    val errors =
        case+ native_text_analyze(assets, source, buf_len(source), AutoLtr()) of
        | ~NativeAnalysisRejected(e) => 1
        | ~NativeAnalysisAccepted(a) => let
                val latin = native_text_analysis_script(a, 0)
                and arabic = native_text_analysis_script(a, 7)
                val ok = mixed_ok(a, latin, arabic)
                val () = native_text_analysis_dispose(a)
            in
                if ok then 0 else 1
            end
    val () = buf_free(source)
in
    errors
end

fun normalized_ok{n:nat}(a: !NativeTextAnalysisOf(n)): bool = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
in
    ieq(scalar_count(text), 3)
        andalso scalar_value_is(text, 0, 350)
        andalso scalar_start_is(text, 0, 0)
        andalso scalar_end_is(text, 0, 3)
        andalso scalar_value_is(text, 2, 304)
        andalso scalar_start_is(text, 2, 4)
        andalso scalar_end_is(text, 2, 7)
end

fun normalized(assets: !NativeTextAssets): int = let
    val source = bytes("Ş İ")
    val errors =
        case+ native_text_analyze(assets, source, buf_len(source), AutoLtr()) of
        | ~NativeAnalysisRejected(e) => 1
        | ~NativeAnalysisAccepted(a) => let
                val ok = normalized_ok(a)
                val () = native_text_analysis_dispose(a)
            in
                if ok then 0 else 1
            end
    val () = buf_free(source)
in
    errors
end

fun empty(assets: !NativeTextAssets): int = let
    val source = buf_make(0)
    val errors =
        case+ native_text_analyze(assets, source, 0, AutoLtr()) of
        | ~NativeAnalysisRejected(e) => 1
        | ~NativeAnalysisAccepted(a) => let
                val ok = ieq(native_text_analysis_count(a), 0) andalso probe_mandatory(a, 0)
                val () = native_text_analysis_dispose(a)
            in
                if ok then 0 else 1
            end
    val () = buf_free(source)
in
    errors
end

fun invalid(assets: !NativeTextAssets): int = let
    val source = buf_make(1)
    val errors =
        case+ native_text_analyze(assets, source, buf_cap(source) + 1, AutoLtr()) of
        | ~NativeAnalysisRejected(e) => 0
        | ~NativeAnalysisAccepted(a) => let
                val () = native_text_analysis_dispose(a)
            in
                1
            end
    val () = buf_free(source)
in
    errors
end

#include "font/native/text/native_analysis_window_cases.hats"

fun cases(): int =
    if ine(argument_count(), 3) then
        1
    else
        case+ native_text_assets_open(@{generated = argument_at(1), source = argument_at(2)}) of
        | ~NativeAssetsRejected(e) => 1
        | ~NativeAssetsAccepted(assets) => let
                val errors =
                    mixed(assets)
                        + normalized(assets)
                        + empty(assets)
                        + invalid(assets)
                        + native_text_item_cases(assets)
                        + native_analysis_window_cases(assets)
                val () = native_text_assets_dispose(assets)
            in
                errors
            end

fun ownership(before: int): int = if ieq(before, mem_live()) then 0 else 1

implement main0() = let
    val before = mem_live()
    val errors = cases()
    val owned = ownership(before)
    val () = println!("event=native_text_analysis errors=", errors, " buf_errors=", owned)
in
    if igt((errors + (owned)), 0) then exit(1) else ()
end
