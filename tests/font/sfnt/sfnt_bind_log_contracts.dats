(* The log line of a face whose bytes are not the ones it was parsed from (core_runtime/font_files
   face_load). A file's face is parsed from the bytes it is installed with, so the broken face is made
   here: a fixture font parsed, then installed as the fallback over an image one byte longer. The same
   image first: no line. CTest reads the lines, in order. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/resources/font.sats"
staload "data_font/private/font_storage.sats"
staload "core_runtime/font_files.sats"
staload "font/resources/font_fixture.sats"

(* The bytes a face is installed with: the parsed ones, or one byte more. *)
datatype Installed =
      InstalledSame
    | InstalledLonger

fn image_of(installed: Installed): Buf =
    case+ installed of
    | InstalledSame() => fixture_font(Fixture4())
    | InstalledLonger() => let
            var b = fixture_font(Fixture4())
            val () = buf_push(b, 0)
        in
            b
        end

fn loaded(use: FaceUse): bool =
    case+ face_load(use) of
    | ~FaceLoaded() => true
    | ~FaceLoadFailed(_) => false

fn bind_errors(installed: Installed): Nat = let
    var parsed = fixture_font(Fixture4())
in
    case+ sfnt_parse(parsed) of
    | ~InvalidSfnt(_) => let
            val () = buf_free(parsed)
        in
            1
        end
    | ~ValidSfnt(info, loca) => let
            val () = buf_free(parsed)
            val f = font_open()
            val bind = install_fallback(f, image_of(installed), info, loca)
            val taken = loaded(@{verdict = FaceTaken(), note = SfntNoteNone(), bind = bind})
            val () = font_free(f)
        in
            test_miss(taken)
        end
end

implement main0() = let
    val () = println!("event=sfnt_bind_log image=same")
    val same = bind_errors(InstalledSame())
    val () = println!("event=sfnt_bind_log image=longer")
    val longer = bind_errors(InstalledLonger())
in
    println!("event=sfnt_bind_log_contracts errors=", same + longer)
end
