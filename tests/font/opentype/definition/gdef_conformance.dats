#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "font/opentype/definition/gdef_contracts.sats"

datatype TestMode =
      CoreContracts
    | FontContracts

fun fonts(mode: TestMode): int =
    case+ mode of
    | CoreContracts() => 0
    | FontContracts() =>
        gdef_test_font(argument_at(1), 97, 769, GlyphBase())
            + gdef_test_font(argument_at(2), 1576, 1614, GlyphUnclassified())

fun run(mode: TestMode): int = let
    val baseline = mem_live()
    val metadata = gdef_test_metadata()
    val flags = gdef_test_flags()
    val marks = gdef_test_marks()
    val attach = gdef_test_attach()
    val font_errors = fonts(mode)
    val balanced = ieq(mem_live(), baseline)
    val () = println!(
        "event=gdef_conformance metadata_errors=",
        metadata,
        " flag_errors=",
        flags,
        " mark_errors=",
        marks,
        " attach_errors=",
        attach,
        " font_errors=",
        font_errors,
        " ownership_balanced=",
        balanced
    )
in
    ((metadata + flags + marks + attach + font_errors) + test_miss(balanced))
end

implement main0() = let
    val errors =
        if ieq(argument_count(), 1) then
            run(CoreContracts())
        else if ieq(argument_count(), 3) then
            run(FontContracts())
        else
            2
in
    if igt(errors, 0) then exit(errors) else ()
end
