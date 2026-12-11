#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
(* Accepted size window of a font file, in bytes. *)
macdef FACE_FILE_MIN_BYTES = 12
macdef FACE_FILE_MAX_BYTES = 128000000

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "effect/need.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_embedded.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

(* Validated primary and fallback face loading. *)
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/private/font_metrics.sats"

(* The vertical metrics of the primary face; its counts and tables are read from its info. *)
fun install_face_metrics(f: !Font, info: SfntInfo): void = let
    val () = font_set_ascender(f, info.ascender)
    val () = font_set_descender(f, info.descender)
in
    font_set_line_gap(f, info.line_gap)
end

(* The note of a refused face: the directory's own, else the one the TTC unpack left. *)
fun face_refused(error: SfntError, note: SfntNote): FaceUse =
    case+ error.note of
    | SfntNoteNone() => @{used = false, note = note, bind = SfntBindAccepted()}
    | SfntNoteDirectoryHeaderOutsideFile() => @{
            used = false,
            note = error.note,
            bind = SfntBindAccepted()
        }
    | SfntNoteDirectoryInvalid() => @{used = false, note = error.note, bind = SfntBindAccepted()}
    | SfntNoteTtcTableDataSize() => @{used = false, note = error.note, bind = SfntBindAccepted()}
    | SfntNoteTtcStandaloneOverflow() => @{
            used = false,
            note = error.note,
            bind = SfntBindAccepted()
        }

fun face_used(note: SfntNote, bind: SfntBind): FaceUse = @{used = true, note = note, bind = bind}

(* A face is either an embedded reference or the bytes of a file the shell read. *)
macdef FACE_READ_LIMIT_BYTES = 2147483647

fun face_need(path: string, limit: int): Option_vt(Need(nk_file)) =
    if embedded_font_is_ref(path) then
        None_vt()
    else
        Some_vt(NeedFile(need_path(path), limit))

implement font_face_need_primary(path) = face_need(path, FACE_FILE_MAX_BYTES)

implement font_face_need_fallback(path) = face_need(path, FACE_READ_LIMIT_BYTES)

implement font_face_need(path, primary) =
    if primary then
        font_face_need_primary(path)
    else
        font_face_need_fallback(path)

fun file_face(file: Option_vt(Answer(nk_file)), note: &SfntNote): SfntLoaded =
    case+ file of
    | ~None_vt() => RejectedSfnt(SfntIo(~1))
    | ~Some_vt(a) => (
            case+ answer_file(a) of
            | ~FileBytes(b) => sfnt_open_read_noted(TextFile(b), note)
            | ~FileMissing() => sfnt_open_read_noted(TextFileError(~1), note)
            | ~FileRejected(e) => sfnt_open_read_noted(
                    TextFileError(
                        case+ e of
                          IngressTooLarge() => ~2
                        | IngressIoFailed() => 0
                        | IngressMissing() => ~1
                        | IngressBadUtf8() => 0
                        | IngressOutOfRange() => ~1
                        | IngressMalformed() => 0
                    ),
                    note
                )
        )

fun open_face(path: string, file: Option_vt(Answer(nk_file)), note: &SfntNote): SfntLoaded =
    if embedded_font_is_ref(path) then let
        val () = (
            case+ file of
              ~None_vt() => ()
            | ~Some_vt(a) => answer_free(a)
        )
    in
        case+ embedded_font_read(path) of
        | ~TextFileError(code) => RejectedSfnt(SfntIo(code))
        | ~TextFile(image) => sfnt_open_buffer_noted(image, note)
    end else
        file_face(file, note)

(* A primary face file holds more than FACE_FILE_MIN_BYTES and at most FACE_FILE_MAX_BYTES
   (the read refuses a larger one). *)
fun face_size_acceptable(path: string, file: !Option_vt(Answer(nk_file))): bool =
    if embedded_font_is_ref(path) then
        true
    else
        case+ file of
        | None_vt() => false
        | Some_vt(a) => (
                case+ a of
                | AnswerFile(r) => (
                        case+ r of
                        | FileBytes(b) =>
                            igt(buf_len(b), FACE_FILE_MIN_BYTES)
                                andalso ile(buf_len(b), FACE_FILE_MAX_BYTES)
                        | FileMissing() => false
                        | FileRejected(e) => false
                    )
            )

implement font_use_fallback_face(f, path, file) = let
    var note = SfntNoteNone()
in
    case+ open_face(path, file, note) of
    | ~RejectedSfnt(error) => face_refused(error, note)
    | ~LoadedSfnt(face) => let
            val+ ~SfntFace(b, info, loca) = face
            val bind = install_fallback(f, b, info, loca)
            val () = font_note_fallback_path(f, path)
            val () = clear_atlas(f)
            val () = clear_cache(f)
            val () = drop_tex(f)
        in
            face_used(note, bind)
        end
end

implement font_use_symbol_face(f, path, file) = let
    var note = SfntNoteNone()
in
    case+ open_face(path, file, note) of
    | ~RejectedSfnt(error) => face_refused(error, note)
    | ~LoadedSfnt(face) => let
            val+ ~SfntFace(b, info, loca) = face
            val bind = install_symbol(f, b, info, loca)
            val () = clear_atlas(f)
            val () = clear_cache(f)
            val () = drop_tex(f)
        in
            face_used(note, bind)
        end
end

implement font_use_emoji_face(f, path, file) = let
    var note = SfntNoteNone()
in
    case+ open_face(path, file, note) of
    | ~RejectedSfnt(error) => face_refused(error, note)
    | ~LoadedSfnt(face) => let
            val+ ~SfntFace(b, info, loca) = face
            val bind = install_emoji(f, b, info, loca)
            val () = clear_atlas(f)
            val () = clear_cache(f)
            val () = drop_tex(f)
        in
            face_used(note, bind)
        end
end

(* A style face reads no character map and needs no native shaping: only its outlines are
   drawn, in the primary's place (swap_style). *)
implement font_use_style_face(f, face, path, file) = let
    var note = SfntNoteNone()
in
    case+ open_face(path, file, note) of
    | ~RejectedSfnt(error) => face_refused(error, note)
    | ~LoadedSfnt(loaded) => let
            val+ ~SfntFace(b, info, loca) = loaded
        in
            if install_style(f, face, b, info, loca) then let
                val () = clear_atlas(f)
                val () = clear_cache(f)
                val () = drop_tex(f)
            in
                face_used(note, SfntBindAccepted())
            end else
                @{used = false, note = note, bind = SfntBindAccepted()}
        end
end

(* The fallback face for a primary face that has none comes from fontconfig, which the
   shell asks (core_runtime/text_engine_startup: workspace_system_fallback). *)
implement font_has_fallback(f) = font_has_fb(f)

fun fit_px_after_load(f: !Font): void = let
    val cur_px = font_get_px(f)
    val px_val = if cur_px >= 8 then cur_px else 18
    val () = font_set_px_of(f, 0)
in
    font_set_px(f, px_val)
end

fun commit_font(f: !Font, face: SfntFace): SfntBind = let
    val+ ~SfntFace(b, info, loca) = face
    (* The style faces belong to the face being replaced. *)
    val () = drop_style_faces(f)
    val () = put_file(f, b)
    val () = install_face_metrics(f, info)
    val bind = install_face_tables(f, info, loca)
    val () = store_ttf_metrics(f)
    val () = fit_px_after_load(f)
in
    bind
end

implement font_use_face(f, path, file) =
    if not(face_size_acceptable(path, file)) then let
        val () = (
            case+ file of
              ~None_vt() => ()
            | ~Some_vt(a) => answer_free(a)
        )
    in
        @{used = false, note = SfntNoteNone(), bind = SfntBindAccepted()}
    end else let
        var note = SfntNoteNone()
    in
        case+ open_face(path, file, note) of
        | ~RejectedSfnt(error) => face_refused(error, note)
        | ~LoadedSfnt(face) => let
                val () = font_note_primary_path(f, path)
                val bind = commit_font(f, face)
            in
                face_used(note, bind)
            end
    end
