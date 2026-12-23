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
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_embedded.sats"
staload "foundation/work_tally.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

(* Validated primary and fallback face loading. *)
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/private/font_metrics.sats"

(* The vertical metrics of the primary face; its counts and tables are read from its info. *)
fn install_face_metrics(f: !Font, info: SfntInfo):<!wrt> void = let
    val () = font_set_ascender(f, info.ascender)
    val () = font_set_descender(f, info.descender)
in
    font_set_line_gap(f, info.line_gap)
end

implement face_taken(use) =
    case+ use.verdict of
    | FaceTaken() => true
    | FaceUnread() => false
    | FaceSizeRefused() => false
    | FaceParseRefused() => false
    | FaceStyleMismatch() => false

fn face_refused(verdict: FaceVerdict, note: SfntNote):<> FaceUse =
    @{verdict = verdict, note = note, bind = SfntBindAccepted()}

(* The note of a refused face: the directory's own, else the one the TTC unpack left. *)
fn refusal_note(error: SfntError, note: SfntNote):<> SfntNote =
    case+ error.note of
    | SfntNoteNone() => note
    | SfntNoteDirectoryHeaderOutsideFile() => error.note
    | SfntNoteDirectoryInvalid() => error.note
    | SfntNoteTtcTableDataSize() => error.note
    | SfntNoteTtcStandaloneOverflow() => error.note

(* The step that refused a face tells an unread file from bytes that are no face. *)
fn refusal_verdict(kind: SfntErrorKind):<> FaceVerdict =
    case+ kind of
    | SfntReadError() => FaceUnread()
    | SfntDirectoryError() => FaceParseRefused()
    | SfntContainerError() => FaceParseRefused()
    | SfntOutlineError() => FaceParseRefused()
    | SfntMetricsError() => FaceParseRefused()
    | SfntCharacterMapError() => FaceParseRefused()
    | SfntLocationsError() => FaceParseRefused()

fn face_rejected(error: SfntError, note: SfntNote):<> FaceUse =
    face_refused(refusal_verdict(error.kind), refusal_note(error, note))

fn face_used(note: SfntNote, bind: SfntBind):<> FaceUse =
    @{verdict = FaceTaken(), note = note, bind = bind}

(* A face is either an embedded reference or the bytes of a file the shell read. *)
macdef FACE_READ_LIMIT_BYTES = 2147483647

fn face_need{l:int}(path: string, limit: int(l)):<1> Option_vt(Need(nk_file)) =
    if embedded_font_is_ref(path) then
        None_vt()
    else
        Some_vt(NeedFile(need_path(path), limit))

implement font_face_need_primary(path) = face_need(path, FACE_FILE_MAX_BYTES)

implement font_face_need_fallback(path) = face_need(path, FACE_READ_LIMIT_BYTES)

fn file_face(file: Option_vt(Answer(nk_file)), note: &SfntNote):<1> SfntLoaded =
    case+ file of
    | ~None_vt() => RejectedSfnt(SfntIo(IngressMissing()))
    | ~Some_vt(a) =>
        case+ answer_file(a) of
        | ~FileBytes(b) => sfnt_open_read_noted(TextFile(b), note)
        | ~FileMissing() => sfnt_open_read_noted(TextFileError(IngressMissing()), note)
        | ~FileRejected(e) => sfnt_open_read_noted(TextFileError(e), note)

fn answer_dropped(file: Option_vt(Answer(nk_file))):<1> void =
    case+ file of
    | ~None_vt() => ()
    | ~Some_vt(a) => answer_free(a)

(* The bytes of an embedded face as a file's; a broken table is reported on f. *)
fn embedded_face(f: !Font, path: string):<1> TextFileResult =
    case+ embedded_font_read(path) of
    | ~EmbeddedImage(b) => TextFile(b)
    | ~EmbeddedAbsent() => TextFileError(IngressMissing())
    | ~EmbeddedNoTable() => let
            val () = font_report(f, ReportFont(ReportEmbeddedCount()))
        in
            TextFileError(IngressMissing())
        end
    | ~EmbeddedNegativeSize() => let
            val () = font_report(f, ReportFont(ReportEmbeddedSize()))
        in
            TextFileError(IngressOutOfRange())
        end

fn open_face(
    f: !Font,
    path: string,
    file: Option_vt(Answer(nk_file)),
    note: &SfntNote
):<1> SfntLoaded =
    if embedded_font_is_ref(path) then let
        val () = answer_dropped(file)
    in
        sfnt_open_read_noted(embedded_face(f, path), note)
    end else
        file_face(file, note)

(* A primary face before its bytes are parsed: read and inside the size window, or why not. *)
datatype PrimaryFile =
      PrimaryFileReady
    | PrimaryFileUnread
    | PrimaryFileSize

(* A primary face file holds more than FACE_FILE_MIN_BYTES and at most FACE_FILE_MAX_BYTES
   (the read refuses a larger one). A file that was not read (missing or rejected) has no size: it
   is unread, not refused for its size. An embedded face reads no file. *)
fn primary_file(path: string, file: !Option_vt(Answer(nk_file))):<1> PrimaryFile =
    if embedded_font_is_ref(path) then
        PrimaryFileReady()
    else
        case+ file of
        | None_vt() => PrimaryFileUnread()
        | Some_vt(a) =>
            case+ a of
            | AnswerFile(r) =>
                case+ r of
                | FileBytes(b) =>
                    if buf_len(b) <= FACE_FILE_MIN_BYTES then
                        PrimaryFileSize()
                    else if buf_len(b) > FACE_FILE_MAX_BYTES then
                        PrimaryFileSize()
                    else
                        PrimaryFileReady()
                | FileMissing() => PrimaryFileUnread()
                | FileRejected(_) => PrimaryFileUnread()

(* Glyphs drawn before a face came in are drawn again. *)
fn drop_drawn_glyphs(f: !Font):<1> void = let
    val () = clear_atlas(f)
    val () = clear_cache(f)
in
    drop_tex(f)
end

(* Only the fallback's path is noted: another thread opens it again (font_source_paths). *)
fn install_side(
    f: !Font,
    side: SideFace,
    path: string,
    b: Buf,
    info: SfntInfo,
    loca: SfntLoca
):<1> SfntBind =
    case+ side of
    | SideFallback() => let
            val bind = install_fallback(f, b, info, loca)
            val () = font_note_fallback_path(f, path)
        in
            bind
        end
    | SideSymbol() => install_symbol(f, b, info, loca)
    | SideEmoji() => install_emoji(f, b, info, loca)

fn use_side_face(
    f: !Font,
    side: SideFace,
    path: string,
    file: Option_vt(Answer(nk_file))
):<1> FaceUse = let
    var note = SfntNoteNone()
in
    case+ open_face(f, path, file, note) of
    | ~RejectedSfnt(error) => face_rejected(error, note)
    | ~LoadedSfnt(face) => let
            val+ ~SfntFace(b, info, loca) = face
            val bind = install_side(f, side, path, b, info, loca)
            val () = drop_drawn_glyphs(f)
        in
            face_used(note, bind)
        end
end

implement font_use_fallback_face(f, path, file) = use_side_face(f, SideFallback(), path, file)

implement font_use_symbol_face(f, path, file) = use_side_face(f, SideSymbol(), path, file)

implement font_use_emoji_face(f, path, file) = use_side_face(f, SideEmoji(), path, file)

(* A style face reads no character map and needs no native shaping: only its outlines are
   drawn, in the primary's place (swap_style). *)
implement font_use_style_face(f, face, path, file) = let
    var note = SfntNoteNone()
in
    case+ open_face(f, path, file, note) of
    | ~RejectedSfnt(error) => face_rejected(error, note)
    | ~LoadedSfnt(loaded) => let
            val+ ~SfntFace(b, info, loca) = loaded
        in
            if install_style(f, face, b, info, loca) then let
                val () = drop_drawn_glyphs(f)
            in
                face_used(note, SfntBindAccepted())
            end else
                face_refused(FaceStyleMismatch(), note)
        end
end

(* The fallback face for a primary face that has none comes from fontconfig, which the
   shell asks (core_runtime/text_engine_startup: workspace_system_fallback). *)
implement font_has_fallback(f) = font_has_fb(f)

fn fit_px_after_load(f: !Font):<1> void = let
    val cur_px = font_get_px(f)
    val px_val = if cur_px >= 8 then cur_px else 18
    val () = font_set_px_of(f, 0)
in
    font_set_px(f, px_val)
end

fn commit_font(f: !Font, face: SfntFace):<1> SfntBind = let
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

fn primary_opened(f: !Font, path: string, file: Option_vt(Answer(nk_file))):<1> FaceUse = let
    var note = SfntNoteNone()
in
    case+ open_face(f, path, file, note) of
    | ~RejectedSfnt(error) => face_rejected(error, note)
    | ~LoadedSfnt(face) => let
            val () = font_note_primary_path(f, path)
            val bind = commit_font(f, face)
        in
            face_used(note, bind)
        end
end

fn primary_refused(verdict: FaceVerdict, file: Option_vt(Answer(nk_file))):<1> FaceUse = let
    val () = answer_dropped(file)
in
    face_refused(verdict, SfntNoteNone())
end

implement font_use_face(f, path, file) =
    case+ primary_file(path, file) of
    | PrimaryFileReady() => primary_opened(f, path, file)
    | PrimaryFileUnread() => primary_refused(FaceUnread(), file)
    | PrimaryFileSize() => primary_refused(FaceSizeRefused(), file)
