#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/core/glyph_nominal.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/core/glyph_nominal_contracts.sats"
staload "data_text/unicode/unicode_property.sats"
staload "font/opentype/shape/ot_shape_contracts.sats"

fun note(face: !SfntFace, db: !UnicodeDb): Nat =
    if ieq(argument_count(), 6) then
        nominal_test_file(face, db, argument_at(5))
    else
        0

fun latin(path: string, db: !UnicodeDb): Nat =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(face) => let
            val errors =
                nominal_test_mixed(face, db)
                    + nominal_test_malformed(face, db)
                    + nominal_test_stress(face, db)
                    + note(face, db)
            val () = sfnt_dispose(face)
        in
            errors
        end

fun arabic(path: string, db: !UnicodeDb, joining: !PropertyMap(3)): Nat =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(face) => let
            val errors =
                nominal_test_mixed(face, db)
                    + nominal_test_malformed(face, db)
                    + nominal_test_stress(face, db)
                    + note(face, db)
            val ccmp = nominal_test_arabic(face, db, joining)
            val scheduled = shape_test_font(face, db, joining)
            val () = sfnt_dispose(face)
            val () = println!(
                "event=glyph_nominal_arabic source_errors=",
                errors,
                " ccmp_form_errors=",
                ccmp
            )
            val () = println!("event=ot_shape_arabic_font errors=", scheduled)
        in
            errors + ccmp + scheduled
        end

fun joining(latin_path: string, arabic_path: string, db: !UnicodeDb, path: string): Nat =
    case+ property_load(text_file_read(path), JoiningProperty()) of
    | ~PropertyRejected(e) => 1
    | ~PropertyLoaded(map) => let
            val errors = latin(latin_path, db) + arabic(arabic_path, db, map)
            val () = property_dispose(map)
        in
            errors
        end

implement nominal_test_fonts(latin, arabic, unicode, joining_path) =
    case+ unicode_load(text_file_read(unicode)) of
    | ~UnicodeDataError() => 1
    | ~UnicodeLoaded(db) => let
            val errors = joining(latin, arabic, db, joining_path)
            val () = unicode_dispose(db)
        in
            errors
        end
