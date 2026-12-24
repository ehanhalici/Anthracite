(* The runner of tests/ingress/verify_remove_tree.py: removes the tree at argv[1] through the
   door (FsRemoveTree) and prints how it ended. The script builds the tree in a directory of its
   own and looks at the disk afterwards. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/process.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "support/test_os_airlock.sats"

fun remove_at(pf: !Ingress | path: string): void =
    case+ ingress_answer(pf | NeedOp(FsRemoveTree(need_path(path)))) of
    | ~AnswerOp(r) =>
        case+ r of
        | ~EffectDone() => println!("event=remove_tree status=done")
        | ~EffectFailed(e) =>
            println!("event=remove_tree status=failed reason=", ingress_error_name(e))

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val () =
        if ieq(argument_count(), 2) then
            remove_at(pf | argument_at(1))
        else
            println!("event=remove_tree status=failed reason=usage")
    prval () = ingress_close(pf)
in
    println!("event=remove_tree buf_errors=", test_miss(ieq(before, mem_live())))
end
