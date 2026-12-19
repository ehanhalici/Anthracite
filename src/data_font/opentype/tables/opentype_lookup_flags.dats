#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/tables/opentype_lookup_flags.sats"

(* A lookup flag word is a uint16 whose bits 5..7 are reserved; the bits below are the flags and the
   high byte is the mark attachment class. *)
implement ot_lookup_flags_at(code) =
    if (code / 32) % 8 != 0 then
        FlagsRejected(OtFormat())
    else
        FlagsAccepted(@{
            rtl = code % 2 = 1,
            ignoreBase = (code / 2) % 2 = 1,
            ignoreLigature = (code / 4) % 2 = 1,
            ignoreMarks = (code / 8) % 2 = 1,
            useMarkSet = (code / 16) % 2 = 1,
            attachment = code / 256
        })

implement ot_lookup_flags_of(code0) = let
    val code = airlock_int(code0)
in
    if code < 0 then
        FlagsRejected(OtFormat())
    else if code > WORD16_MAX_VALUE then
        FlagsRejected(OtFormat())
    else
        ot_lookup_flags_at(code)
end

fn skips_mark(f: OtLookupFlags, attachment: int, member: bool):<1> bool =
    if f.ignoreMarks then
        true
    else if f.useMarkSet then
        not(member)
    else
        igt(f.attachment, 0) andalso ine(f.attachment, attachment)

implement ot_lookup_skips_context(f, k, attachment, member) =
    case+ k of
    | GlyphUnclassified() => false
    | GlyphBase() => f.ignoreBase
    | GlyphLigature() => f.ignoreLigature
    | GlyphMark() => skips_mark(f, attachment, member)
    | GlyphComponent() => false
