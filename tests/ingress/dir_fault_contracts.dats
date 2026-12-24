(* The runner of tests/ingress/verify_dir_fault.py: reads the directory at argv[2] through the door
   as argv[1] says (list, stamped, resolve, frames, catalog, watch) and prints what the reader was given. The
   script makes the directory, and makes opening it or its listing fail. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "core_runtime/work_publish.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/watch.sats"
staload "search/ix_store.sats"
staload "ui_workspace/render/ui_render.sats"
staload "ui_workspace/application/search_effects.sats"
staload "ui_workspace/application/render_effects.sats"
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

fun print_refused(e: IngressError): void =
    println!("event=dir_fault status=refused reason=", ingress_error_name(e))

fun list_at(pf: !Ingress | path: string): void =
    case+ answer_dir(ingress_answer(pf | NeedDir(need_path(path)))) of
    | ~DirListed(xs) => print_list(xs)
    | ~DirCut(xs, _) => print_list(xs)
    | ~DirMissing() => println!("event=dir_fault status=missing")
    | ~DirRefused(e) => print_refused(e)

fun stamped_at(pf: !Ingress | path: string): void =
    case+ answer_stamped_dir(ingress_answer(
        pf | NeedStampedDir(need_path(path), StampModified())
    )) of
    | ~StampedListed(xs) => print_stamped(xs)
    | ~StampedCut(xs, _) => print_stamped(xs)
    | ~StampedMissing() => println!("event=dir_fault status=missing")
    | ~StampedRefused(e) => print_refused(e)

fun resolve_at(pf: !Ingress | vault: string, rel: string): void = let
    val root = need_path(vault)
    val link = need_path(rel)
    var found = buf_make(64)
    val answer = render_resolve(pf | root, link, found)
    val () = buf_free(root)
    val () = buf_free(link)
    val () = buf_terminate(found)
    val label = (
        case+ answer of
        | LinkTold() => "resolved="
        | LinkUntold() => "untold="
    ): string
    val () = println!(label, buf_cstr(found))
in
    buf_free(found)
end

(* The memo's one request was looked up again, as a frame that shows the same link does. *)
fun memo_used(m: Memo): Memo =
    case+ m of
    | ~MemoNil() => MemoNil()
    | ~MemoCons(key, slot, _, rest) => MemoCons(key, slot, true, rest)

fun print_slot(slot: !MemoSlot): void =
    case+ slot of
    | SlotPath(Some_vt(path), _) => println!("resolved=", buf_cstr(path))
    | SlotPath(None_vt(), _) => println!("untold=")
    | SlotAsked() => println!("asked")
    | SlotFlat(_) => println!("flat")
    | SlotNote(_) => println!("note")
    | SlotFile(_) => println!("file")

fun print_slots{n:nat} .<n>. (m: !MemoList(n)): void =
    case+ m of
    | MemoNil() => ()
    | MemoCons(_, slot, _, rest) => (print_slot(slot); print_slots(rest))

(* The frames of a watcher that cannot tell of every change: each asks the link again. *)
fun frames_run{n:nat} .<n>. (pf: !Ingress | left: int(n), cache: &Cache >> _): void =
    if left = 0 then
        ()
    else let
        val m = memo_used(cache_memo_take(cache))
        val () = cache_memo_put(cache, m)
        val () = render_refresh(pf | cache)
    in
        frames_run(pf | left - 1, cache)
    end

fun frames_at(pf: !Ingress | vault: string, rel: string): void = let
    var cache: Cache = cache_empty()
    val key = MemoKey(MemoResolve(), need_path(vault), need_path(rel))
    val () = cache_memo_put(cache, MemoCons(key, SlotAsked(), true, MemoNil()))
    val () = render_answer(pf | cache)
    val () = frames_run(pf | 10, cache)
    val m = cache_memo_take(cache)
    val () = print_slots(m)
    val () = memo_free(m)
in
    pending_work_publish(cache_free(cache))
end

(* The search catalog of the vault: how many notes it holds, and whether a search over it is told to
   be partial. *)
fun catalog_at(pf: !Ingress | vault: string): void = let
    var files: IxFiles = ix_files_make()
    var paths = buf_make(0)
    val root = need_path(vault)
    val cover = app_ix_walk_vault(pf | root, files, paths)
    val () = println!("notes=", ix_file_total(files), " cut=", is_catalog_cut(cover))
    val () = buf_free(root)
    val () = buf_free(paths)
in
    ix_files_free(files)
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
    else if cstr_same(what, "frames") then
        frames_at(pf | path, rel)
    else if cstr_same(what, "catalog") then
        catalog_at(pf | path)
    else if cstr_same(what, "watch") then
        watch_at(pf | path)
    else
        println!("event=dir_fault status=failed reason=usage")

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val () =
        if ieq(argument_count(), 4) then
            read_as(pf | argument_at(1), argument_at(2), argument_at(3))
        else
            println!("event=dir_fault status=failed reason=usage")
    prval () = ingress_close(pf)
in
    println!("event=dir_fault buf_errors=", test_miss(ieq(before, mem_live())))
end
