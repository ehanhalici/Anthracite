#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/native/text/native_text_assets.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "core_runtime/font_files.sats"

fun face(pf: !Ingress | path: string, primary: bool): Option_vt(Answer(nk_file)) =
    case+ font_face_need(path, primary) of
    | ~None_vt() => None_vt()
    | ~Some_vt(n) => Some_vt(ingress_answer(pf | n))

fun worker_face(w: !WorkerIngress | path: string, primary: bool): Option_vt(Answer(nk_file)) =
    case+ font_face_need(path, primary) of
    | ~None_vt() => None_vt()
    | ~Some_vt(n) => Some_vt(ingress_worker_answer(w | n))

(* The log line of what the face parse noticed (data_font/sfnt returns it as a note). *)
fun note_face(note: SfntNote): void =
    case+ note of
    | SfntNoteNone() => ()
    | SfntNoteDirectoryHeaderOutsideFile() =>
        println!("event=sfnt_parse status=rejected reason=directory_header_outside_file")
    | SfntNoteDirectoryInvalid() =>
        println!("event=sfnt_parse status=rejected reason=directory_invalid")
    | SfntNoteTtcTableDataSize() =>
        println!("event=sfnt_ttc status=rejected reason=table_data_size")
    | SfntNoteTtcStandaloneOverflow() =>
        println!("event=sfnt_ttc status=rejected reason=standalone_size_overflow")

(* The log line of a face whose bytes are not the ones it was parsed from. *)
fun note_bind(bind: SfntBind): void =
    case+ bind of
    | SfntBindAccepted() => ()
    | SfntBindImageLengthMismatch() => println!(
            "event=sfnt_info_bind status=rejected reason=image_length_mismatch fallback=empty_face"
        )

fun face_loaded(use: FaceUse): bool = let
    val () = note_face(use.note)
    val () = note_bind(use.bind)
in
    use.used
end

implement font_load_file(pf | f, path) = face_loaded(font_use_face(f, path, face(pf | path, true)))

implement font_load_fallback_file(pf | f, path) =
    face_loaded(font_use_fallback_face(f, path, face(pf | path, false)))

implement font_load_symbol_file(pf | f, path) =
    face_loaded(font_use_symbol_face(f, path, face(pf | path, false)))

implement font_load_emoji_file(pf | f, path) =
    face_loaded(font_use_emoji_face(f, path, face(pf | path, false)))

implement font_worker_load_file(w | f, path) =
    face_loaded(font_use_face(f, path, worker_face(w | path, true)))

implement font_worker_load_fallback_file(w | f, path) =
    face_loaded(font_use_fallback_face(f, path, worker_face(w | path, false)))

implement font_worker_load_symbol_file(w | f, path) =
    face_loaded(font_use_symbol_face(f, path, worker_face(w | path, false)))

implement font_worker_load_emoji_file(w | f, path) =
    face_loaded(font_use_emoji_face(f, path, worker_face(w | path, false)))

implement font_load_default(pf | f, sources) =
    if igt(c_strlen(sources.font), 0) andalso font_load_file(pf | f, sources.font) then
        true
    else if igt(c_strlen(sources.primary), 0) andalso font_load_file(pf | f, sources.primary) then
        true
    else
        face_loaded(font_load_embedded_default(f))

(* An engine already on reads nothing. *)
implement font_text_start(pf | f, location, trace) =
    if font_text_active(f) then
        FontTextAlreadyEnabled()
    else
        font_text_enable_traced(
            f,
            location,
            ingress_answer_all(pf | native_text_assets_needs(location)),
            trace
        )

implement font_worker_text_start(w | f, location) =
    if font_text_active(f) then
        FontTextAlreadyEnabled()
    else
        font_text_enable_worker(
            f,
            location,
            ingress_worker_answer_all(w | native_text_assets_needs(location))
        )
