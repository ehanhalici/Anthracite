(* The runner of tests/ingress/verify_dir_fault.py: reads the directory at argv[2] through the door
   as argv[1] says (list, stamped, resolve, watch) and prints what the reader was given. The script
   makes the directory, and makes its listing fail part way. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/watch.sats"
staload "support/test_os_airlock.sats"

(* A dot name is not printed: "." and ".." stand in every listing. *)
fun print_entry(name: Buf): void = let
    val () = buf_terminate(name)
    val () =
        if buf_byte_is(name, 0, 46) then
            ()
        else
            println!("entry=", buf_cstr(name))
in
    buf_free(name)
end

fun print_list{n:nat} .<n>. (xs: DirList(n)): void =
    case+ xs of
    | ~DirListNil() => ()
    | ~DirListCons(name, _, rest) => let
            val () = print_entry(name)
        in
            print_list(rest)
        end

fun print_stamped{n:nat} .<n>. (xs: StampedList(n)): void =
    case+ xs of
    | ~StampedNil() => ()
    | ~StampedCons(name, _, _, _, rest) => let
            val () = print_entry(name)
        in
            print_stamped(rest)
        end

fun list_at(pf: !Ingress | path: string): void =
    case+ answer_dir(ingress_answer(pf | NeedDir(need_path(path)))) of
    | ~DirListed(xs) => print_list(xs)
    | ~DirMissing() => println!("event=dir_fault status=missing")

fun stamped_at(pf: !Ingress | path: string): void =
    case+ answer_stamped_dir(ingress_answer(
        pf | NeedStampedDir(need_path(path), StampModified())
    )) of
    | ~StampedListed(xs) => print_stamped(xs)
    | ~StampedMissing() => println!("event=dir_fault status=missing")

fun resolve_at(pf: !Ingress | vault: string, rel: string): void = let
    val found = answer_resolved(ingress_answer(pf | NeedResolve(need_path(vault), need_path(rel))))
    val () = buf_terminate(found)
    val () = println!("resolved=", buf_cstr(found))
in
    buf_free(found)
end

fun watch_at(pf: !Ingress | path: string): void = let
    var w: Watcher = ingress_watch_open(pf | )
    val root = need_path(path)
    val () = ingress_watch_tree(pf | w, root)
    val () = buf_free(root)
    val () = println!("complete=", ingress_watch_complete(w))
in
    ingress_watch_close(w)
end

fun read_as(pf: !Ingress | what: string, path: string, rel: string): void =
    if cstr_same(what, "list") then
        list_at(pf | path)
    else if cstr_same(what, "stamped") then
        stamped_at(pf | path)
    else if cstr_same(what, "resolve") then
        resolve_at(pf | path, rel)
    else if cstr_same(what, "watch") then
        watch_at(pf | path)
    else
        println!("event=dir_fault status=failed reason=usage")

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val () =
        if ieq(c_argc(), 4) then
            read_as(pf | c_argv(1), c_argv(2), c_argv(3))
        else
            println!("event=dir_fault status=failed reason=usage")
    prval () = ingress_close(pf)
in
    println!("event=dir_fault buf_errors=", test_miss(ieq(before, mem_live())))
end
