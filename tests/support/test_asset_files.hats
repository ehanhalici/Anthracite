(* The Unicode asset files a harness reads itself (tests may read directly; the program reads
   them through the door: core_runtime/font_files.sats font_text_start), then the assets are
   built from them as the program builds them. Only the reader and the request face link. *)
staload "mem.sats"
staload "os/files.sats"
#include "support/test_files.hats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/native/text/native_text_assets.sats"

fun test_asset_read(n: Need(nk_file)): Answer(nk_file) =
    case+ n of
    | ~NeedFile(p, limit) => let
            val r = (
                case+ text_file_read_max(buf_cstr(p), airlock_int(limit)) of
                | ~TextFile(b) => FileBytes(b)
                | ~TextFileError(e) =>
                    if fs_exists(buf_cstr(p)) != 1 then
                        FileMissing()
                    else
                        FileRejected(
                            case+ e of
                            | IngressTooLarge() => IngressTooLarge()
                            | IngressMissing() => IngressIoFailed()
                            | IngressIoFailed() => IngressIoFailed()
                            | IngressBadUtf8() => IngressIoFailed()
                            | IngressOutOfRange() => IngressIoFailed()
                            | IngressMalformed() => IngressIoFailed()
                        )
            ): FileRead
            val () = buf_free(p)
        in
            AnswerFile(r)
        end

fun test_asset_answers{n:nat} .<n>. (
    xs: Needs(nk_file, n),
    acc: Answers(nk_file, 0)
): Answers(nk_file, n) = let
    fun walk{a,b:nat} .<a>. (
        xs: Needs(nk_file, a),
        acc: Answers(nk_file, b)
    ): Answers(nk_file, a + b) =
        case+ xs of
        | ~NeedsNil() => acc
        | ~NeedsCons(x, rest) => walk(rest, AnswersCons(test_asset_read(x), acc))
in
    answers_reverse(walk(xs, acc))
end

fun native_text_assets_open(location: NativeAssetLocation): NativeTextAssetsRead =
    native_text_assets_load(
        location,
        test_asset_answers(native_text_assets_needs(location), AnswersNil())
    )
