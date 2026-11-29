#include "font/native/ownership/font_native_test.hats"
#include "support/test_errors.hats"
#include "support/test_asset_files.hats"

fun copy{c,n,i:nat} .<n>. (left: int(n), s: string, b: !BufN(c), index: int(i)): void =
    if left = 0 then
        ()
    else if index < bufn_capacity(b) then let
        val () = bufn_set(b, index, c_str_byte(s, index))
    in
        copy(left - 1, s, b, index + 1)
    end else
        ()

fun itemized_cases{kA:nat}{n:nat}{c:pos}(
    r: !Rend,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(kA),
    contexts: !NativeTextContextsOf(c),
    items: NativeTextItemsOf(n)
): Nat = let
    val errors: Nat =
        if native_text_items_count(items) = 2 then
            native_font_cases(r, assets, a, contexts, items)
        else
            1
    val () = native_text_items_dispose(items)
in
    errors
end

fun itemized{k:nat}{c:pos}(
    r: !Rend,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(k),
    contexts: !NativeTextContextsOf(c)
): Nat =
    case+ native_text_items_make(a) of
    | ~NativeItemsRejected(e) => 1
    | ~NativeItemsAccepted(items) => itemized_cases(r, assets, a, contexts, items)

fun analyzed{k:nat}(r: !Rend, assets: !NativeTextAssets, a: NativeTextAnalysisOf(k)): Nat = let
    val errors = (
        case+ native_text_context_make(assets, a) of
        | ~NativeContextRejected(e) => 1
        | ~NativeContextAccepted(contexts) => let
                val result: Nat = itemized(r, assets, a, contexts)
                val () = native_text_context_dispose(contexts)
            in
                result
            end
    ): Nat
    val () = native_text_analysis_dispose(a)
in
    errors
end

fun loaded(r: !Rend, assets: !NativeTextAssets): Nat = let
    val text = "Ş İ بَّ"
    val size = airlock_int(c_strlen(text))
    val bn = bufn_make(airlock_pos(imax(size, 1)))
in
    if size >= 0 then let
        val () = copy(size, text, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, size)
        val errors = (
            case+ native_text_analyze(assets, b, size, AutoLtr()) of
            | ~NativeAnalysisRejected(e) => 1
            | ~NativeAnalysisAccepted(a) => analyzed(r, assets, a)
        ): Nat
        val () = buf_free(b)
    in
        errors
    end else let
        val () = bufn_free(bn)
        val () = println!("event=test_fixture status=rejected reason=negative_length")
    in
        1
    end
end

implement native_font_suite(r) =
    if ine(c_argc(), 7) then
        0
    else
        case+ native_text_assets_open(@{generated = c_argv(5), source = c_argv(6)}) of
        | ~NativeAssetsRejected(e) => 1
        | ~NativeAssetsAccepted(assets) => let
                val errors: Nat =
                    (((loaded(r, assets) + native_span_cases(r, assets))
                        + native_span_boundary_cases(r, assets))
                        + (((native_text_service_cases(r) + native_span_partition_cases(r, assets))
                            + native_workspace_startup_case(r))
                            + ((native_span_missing_cases(r, assets)
                                + native_doc_navigation_cases())
                                + native_font_registry_cases())))
                val () = native_text_assets_dispose(assets)
                val () = println!("event=native_font_owner errors=", errors)
            in
                errors
            end
