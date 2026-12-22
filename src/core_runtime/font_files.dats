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
staload "flag.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/native/text/native_text_assets.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "core_runtime/font_files.sats"

fn face(pf: !Ingress | need: Option_vt(Need(nk_file))):<1> Option_vt(Answer(nk_file)) =
    case+ need of
    | ~None_vt() => None_vt()
    | ~Some_vt(n) => Some_vt(ingress_answer(pf | n))

fn worker_face(w: !WorkerIngress | need: Option_vt(Need(nk_file))):<1> Option_vt(Answer(nk_file)) =
    case+ need of
    | ~None_vt() => None_vt()
    | ~Some_vt(n) => Some_vt(ingress_worker_answer(w | n))

(* The log line of what the face parse noticed (data_font/sfnt returns it as a note). *)
fn note_face(note: SfntNote):<1> void =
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
fn note_bind(bind: SfntBind):<1> void =
    case+ bind of
    | SfntBindAccepted() => ()
    | SfntBindImageLengthMismatch() => println!(
            "event=sfnt_info_bind status=rejected reason=image_length_mismatch fallback=empty_face"
        )

implement face_load_free(load) =
    case+ load of
    | ~FaceLoaded() => ()
    | ~FaceLoadFailed(_) => ()

fn face_loaded(use: FaceUse):<1> FaceLoad = let
    val () = note_face(use.note)
    val () = note_bind(use.bind)
in
    if face_taken(use) then
        FaceLoaded()
    else
        FaceLoadFailed(use)
end

implement font_load_file(pf | f, path) =
    face_loaded(font_use_face(f, path, face(pf | font_face_need_primary(path))))

implement font_load_fallback_file(pf | f, path) =
    face_loaded(font_use_fallback_face(f, path, face(pf | font_face_need_fallback(path))))

implement font_load_symbol_file(pf | f, path) =
    face_loaded(font_use_symbol_face(f, path, face(pf | font_face_need_fallback(path))))

implement font_load_emoji_file(pf | f, path) =
    face_loaded(font_use_emoji_face(f, path, face(pf | font_face_need_fallback(path))))

implement font_worker_load_file(w | f, path) =
    face_loaded(font_use_face(f, path, worker_face(w | font_face_need_primary(path))))

implement font_worker_load_fallback_file(w | f, path) =
    face_loaded(font_use_fallback_face(f, path, worker_face(w | font_face_need_fallback(path))))

implement font_worker_load_symbol_file(w | f, path) =
    face_loaded(font_use_symbol_face(f, path, worker_face(w | font_face_need_fallback(path))))

implement font_worker_load_emoji_file(w | f, path) =
    face_loaded(font_use_emoji_face(f, path, worker_face(w | font_face_need_fallback(path))))

(* The log line of a style face of the loaded default face that is not there: its style is
   drawn from the regular face. *)
fn style_noted(f: !Font, face: StyleFace, name: string):<1> void =
    if font_has_style_face(f, face) then
        ()
    else
        println!("event=font_style face=", name, " status=unavailable")

implement font_load_default(pf | f) =
    case+ face_loaded(font_load_embedded_default(f)) of
    | ~FaceLoadFailed(use) => FaceLoadFailed(use)
    | ~FaceLoaded() => let
            val () = style_noted(f, StyleFaceStrong(), "strong")
            val () = style_noted(f, StyleFaceItalic(), "italic")
            val () = style_noted(f, StyleFaceLight(), "light")
        in
            FaceLoaded()
        end

(* An engine already on reads nothing. *)
implement font_text_start(pf | f, location, trace) =
    if font_text_active(f) then
        FontTextAlreadyEnabled()
    else
        font_text_enable_traced(
            f,
            location,
            ingress_answer_all(pf | native_text_assets_needs(location)),
            toggle_of(trace)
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
