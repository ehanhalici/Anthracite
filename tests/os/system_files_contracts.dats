(* The runner of tests/os/verify_system_contracts.py for the contract of os/files.sats: over the backend of
   the operating system the program is built for, in the directory at argv[1], which is new and empty but
   for the symbolic links the script made. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/process.sats"
#include "./files_contract.hats"

(* What src/os_posix is known to break: nothing. A sentence it is found to break is named here until the
   backend is mended, and is an error once it holds. *)
implement sentence_known(name) = SentenceHolds()

implement main0() = let
    val before = mem_live()
    var errors: Nat = 0
    val () = files_contract(argument_at(1), errors)
    val () = sentence("no_buffer_stays", before = mem_live(), errors)
in
    println!("event=system_files_contracts errors=", errors)
end
