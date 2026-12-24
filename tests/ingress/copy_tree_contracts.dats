(* The runner of tests/ingress/verify_copy_tree.py: copies the tree at argv[1] to argv[2] through
   the door (FsCopyTree) and prints how it ended. The script builds the tree in a directory of its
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

fun copy_at(pf: !Ingress | src: string, dst: string): void =
    case+ ingress_answer(pf | NeedOp(FsCopyTree(need_path(src), need_path(dst)))) of
    | ~AnswerOp(r) =>
        case+ r of
        | ~EffectDone() => println!("event=copy_tree status=done")
        | ~EffectFailed(e) =>
            println!("event=copy_tree status=failed reason=", ingress_error_name(e))

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val () =
        if ieq(argument_count(), 3) then
            copy_at(pf | argument_at(1), argument_at(2))
        else
            println!("event=copy_tree status=failed reason=usage")
    prval () = ingress_close(pf)
in
    println!("event=copy_tree buf_errors=", test_miss(ieq(before, mem_live())))
end
