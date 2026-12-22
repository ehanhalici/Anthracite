#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "text/utf8/utf8_contracts.sats"

implement main0() = let
    val before = mem_live()
    val scalars = utf8_test_scalars()
    val boundaries = utf8_test_boundaries()
    val storage = utf8_test_storage()
    val balanced = ieq(before, mem_live())
    val () = println!(
        "event=utf8_conformance valid_scalars=1112064 scalar_errors=",
        scalars,
        " boundary_errors=",
        boundaries,
        " storage_errors=",
        storage,
        " ownership_balanced=",
        balanced
    )
    val errors = ((scalars + boundaries + storage) + test_miss(balanced))
in
    if igt(errors, 0) then exit(errors) else ()
end
