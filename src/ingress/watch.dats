(* ingress/watch.sats: the watcher of the system (os/change_watch.sats) under the capability, and the
   unsaved copies. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/change_watch.sats"
staload "os/files.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/watch.sats"
#include "ingress/ingress_door.hats"

implement watcher_idle() = change_watch_idle()

implement ingress_watch_open(pf | ) = change_watch_open()

implement ingress_watch_close(w) = change_watch_close(w)

implement ingress_watch_wake(w) = change_watch_wake(w)

implement ingress_watch_tree(pf | w, root) = change_watch_tree(w, root)

implement ingress_watch_poll(pf | w) = change_watch_poll(w)

implement ingress_watch_complete(w) = change_watch_complete(w)

(* ---- The unsaved copies --------------------------------------------------------- *)

(* The length of the folder part of the first l bytes of b: up to its last '/'. *)
fun folder_length{m:nat | m <= SZ_MAX}{l,i,s:nat | l <= m; i <= l; s <= l} .<l-i>. (
    b: !BufN(m),
    l: int(l),
    i: int(i),
    last: int(s)
): [r:nat | r <= l] int(r) =
    if i >= l then
        last
    else if bufn_get(b, i) = 47 then
        folder_length(b, l, i + 1, i)
    else
        folder_length(b, l, i + 1, last)

(* The folder part of the path p. *)
fun folder_of(p: !Buf): Buf = let
    val () = buf_index_borrow(p)
    val keep = folder_length(p, bufn_len(p), 0, 0)
    var root: Buf = buf_make(keep + 1)
    val () = buf_append_range(root, p, 0, keep)
    val () = buf_unindex_borrow(p)
in
    root
end

implement ingress_watch_copies(pf | w) = let
    (* any note's copy: asking for it also makes the folder *)
    val raw = vfs_path_of("x")
    val () = buf_trim_nul(raw)
    var root: Buf = folder_of(raw)
    val () = buf_free(raw)
    val () = ingress_watch_tree(pf | w, root)
in
    buf_free(root)
end

(* change holds exactly the bytes of name. *)
fun same_path(change: !Buf, name: !Buf): bool = let
    val n = buf_len(name)
in
    if n > 0 then
        buf_len(change) = n andalso buf_range_eq(change, 0, name, 0, n)
    else
        false
end

implement ingress_copy_of(path, change) = let
    val terminated = need_path_of(path)
    var name: Buf = vfs_name_of(buf_cstr(terminated))
    val () = buf_free(terminated)
    val () = buf_trim_nul(name)
    val n = buf_len(name)
    val plain = same_path(change, name)
    val () = buf_push_cstr_range(name, ".base", 0, 5)
    val with_base = same_path(change, name)
    val base = n > 0 andalso with_base
    val () = buf_free(name)
in
    plain orelse base
end
