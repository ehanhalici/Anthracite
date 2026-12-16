(* The inotify side of watch.sats: watches added per directory, the event records decoded
   from the bytes the kernel writes (struct inotify_event: wd, mask, cookie and len as four
   32-bit words, then len bytes of the name, zero padded). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/watch.sats"

(* Linux ABI values (sys/inotify.h). *)
macdef IN_NONBLOCK_CLOEXEC = 526336
(* close_write, moved_from, moved_to, create, delete; only directories are watched. *)
macdef WATCH_MASK = 16778184
macdef IN_MOVED_TO_BIT = 128
macdef IN_CREATE_BIT = 256
macdef IN_Q_OVERFLOW_BIT = 16384
macdef IN_IGNORED_BIT = 32768
macdef IN_ISDIR_BIT = 1073741824

macdef EVENT_HEADER_BYTES = 16
macdef READ_BYTES = 16384
(* One poll reads at most this many buffers; the rest waits for the next one. *)
macdef READS_PER_POLL = 64
macdef WATCH_LIMIT = 20000
macdef ENTRY_WORDS = 3
macdef TREE_WALK_FUEL = 1000000

implement changes_free(xs) = let
    fun walk{n:nat} .<n>. (xs: Changes(n)): void =
        case+ xs of
        | ~ChangesNil() => ()
        | ~ChangesCons(p, rest) => let
                val () = buf_free(p)
            in
                walk(rest)
            end
in
    walk(xs)
end

(* ---- The table: three words per watch (wd, offset, length of its path) ---------- *)

fun table_get(t: &Buf >> _, i: int): int = let
    val k = airlock_int(i)
in
    if k >= 0 then let
        val () = buf_index_var(t)
        val () = bufn_reserve(t, 4 * k + 4)
        val v = bufn_get32(t, k)
        val () = buf_unindex_var(t)
    in
        v
    end else
        ~1
end

fun table_set(t: &Buf >> _, i: int, v: int): void = let
    val k = airlock_int(i)
in
    if k >= 0 then let
        val () = buf_index_var(t)
        val () = bufn_reserve(t, 4 * k + 4)
        val () = bufn_set32(t, k, v)
    in
        buf_unindex_var(t)
    end else
        ()
end

(* The entry of wd, or ~1. *)
fun find_watch{k:nat} .<k>. (left: int(k), table: &Buf >> _, wd: int, i: int): int =
    if left = 0 then
        ~1
    else if ieq(table_get(table, imul(i, ENTRY_WORDS)), wd) then
        i
    else
        find_watch(left - 1, table, wd, iadd(i, 1))

fun entry_of(table: &Buf >> _, count: int, wd: int): int = let
    val n = airlock_int(count)
in
    if n >= 0 then find_watch(n, table, wd, 0) else ~1
end

(* Something escapes this watcher from now on. *)
fun watch_missed(w: !Watcher >> _): void = let
    val+ @WatcherOf(_, _, _, _, missed) = w
    val () = missed := iadd(missed, 1)
    prval () = fold@(w)
in
end

(* Watches the directory dir (a terminated path); a wd already known gets its new path. *)
fun watch_one(w: !Watcher >> _, dir: !Buf): void = let
    val+ @WatcherOf(fd, table, paths, count, missed) = w
    val wd = (
        if ige(fd, 0) andalso ilt(count, WATCH_LIMIT) then
            os_inotify_add_watch(fd, buf_cstr(dir), i2u(WATCH_MASK))
        else
            ~1
    ): int
    val () =
        if ige(wd, 0) then let
            val found = entry_of(table, count, wd)
            val i = (if ige(found, 0) then found else count): int
            val () = table_set(table, imul(i, ENTRY_WORDS), wd)
            val () = table_set(table, iadd(imul(i, ENTRY_WORDS), 1), buf_len(paths))
            val () = table_set(table, iadd(imul(i, ENTRY_WORDS), 2), buf_len(dir))
            val () = buf_append_at(paths, dir, 0, buf_len(dir))
        in
            if ilt(found, 0) then
                count := iadd(count, 1)
            else
                ()
        end else let
            val () = missed := iadd(missed, 1)
        in
            println!("event=watch status=failed path=", buf_cstr(dir))
        end
    prval () = fold@(w)
in
end

(* dir + "/" + name[0, len), terminated. *)
fun child_of(dir: !Buf, name: !Buf, len: int): Buf = let
    var p: Buf = buf_make(iadd(iadd(buf_len(dir), len), 2))
    val () = buf_append_at(p, dir, 0, buf_len(dir))
    val () = buf_push(p, 47)
    val () = buf_append_at(p, name, 0, len)
    val () = buf_terminate(p)
in
    p
end

datavtype Pending(int) =
    | PendingNil(0) of ()
    | {n:nat} PendingCons(n + 1) of (Buf, Pending(n))

fun pending_free{n:nat} .<n>. (xs: Pending(n)): void =
    case+ xs of
    | ~PendingNil() => ()
    | ~PendingCons(p, rest) => let
            val () = buf_free(p)
        in
            pending_free(rest)
        end

(* The subdirectories of an open directory, put on the stack. *)
fun push_subdirs{k,n:nat} .<k>. (
    pf: !Ingress | left: int(k),
    d: !IngressDir,
    dir: !Buf,
    stack: Pending(n)
): [m:nat] Pending(m) =
    if left = 0 then
        stack
    else let
        var name = buf_make(INGRESS_NAME_MAX + 1)
        val entry = ingress_dir_next(pf | d, name)
    in
        case+ entry of
        | DirEnd() => let
                val () = buf_free(name)
            in
                stack
            end
        | DirFile() => let
                val () = buf_free(name)
            in
                push_subdirs(pf | left - 1, d, dir, stack)
            end
        | DirSub() =>
            if ieq(buf_peek(name, 0), 46) then let
                val () = buf_free(name)
            in
                push_subdirs(pf | left - 1, d, dir, stack)
            end else let
                val len = buf_len(name)
                val child = child_of(dir, name, len)
                val () = buf_free(name)
            in
                push_subdirs(pf | left - 1, d, dir, PendingCons(child, stack))
            end
    end

(* Watches every directory on the stack and below; fuel bounds the walk. *)
fun walk_tree{f,n:nat} .<f>. (
    pf: !Ingress | fuel: int(f),
    w: !Watcher >> _,
    stack: Pending(n)
): void =
    case+ stack of
    | ~PendingNil() => ()
    | ~PendingCons(dir, rest) =>
        if fuel = 0 then let
            val () = watch_missed(w)
            val () = buf_free(dir)
        in
            pending_free(rest)
        end else let
            val () = watch_one(w, dir)
        in
            case+ ingress_dir_open(pf | buf_cstr(dir)) of
            | ~None_vt() => let
                    val () = buf_free(dir)
                in
                    walk_tree(pf | fuel - 1, w, rest)
                end
            | ~Some_vt(d) => let
                    val more = push_subdirs(pf | WATCH_LIMIT, d, dir, rest)
                    val () = ingress_dir_close(pf | d)
                    val () = buf_free(dir)
                in
                    walk_tree(pf | fuel - 1, w, more)
                end
        end

fun watch_below(pf: !Ingress | w: !Watcher >> _, dir: !Buf): void =
    walk_tree(pf | TREE_WALK_FUEL, w, PendingCons(need_path_of(dir), PendingNil()))

implement ingress_watch_open(pf | ) = let
    val fd = os_inotify_init(IN_NONBLOCK_CLOEXEC)
    val () =
        if ilt(fd, 0) then
            println!("event=watch status=unavailable reason=inotify_init")
        else
            ()
in
    WatcherOf(fd, buf_make(64), buf_make(256), 0, 0)
end

implement ingress_watch_close(w) = let
    val+ ~WatcherOf(fd, table, paths, _, _) = w
    val () = if ige(fd, 0) then fs_close(fd) else ()
    val () = buf_free(table)
in
    buf_free(paths)
end

implement ingress_watch_fd(w) = let
    val+ WatcherOf(fd, _, _, _, _) = w
    val v = airlock_int(fd)
in
    if v >= ~1 then v else ~1
end

implement ingress_watch_complete(w) = let
    val+ WatcherOf(fd, _, _, count, missed) = w
in
    ige(fd, 0) andalso igt(count, 0) andalso ieq(missed, 0)
end

(* The watches are removed one by one: the descriptor stays, as the event loop sleeps on
   it (a closed one would silently leave its epoll set). *)
fun drop_watches{k:nat} .<k>. (left: int(k), fd: int, table: &Buf >> _, i: int): void =
    if left = 0 then
        ()
    else let
        val wd = table_get(table, imul(i, ENTRY_WORDS))
        val () =
            if ilt(wd, 0) then
                ()
            else let
                val removed = os_inotify_rm_watch(fd, wd)
                (* a watch the kernel already dropped (its directory is gone) cannot be removed *)
            in
                if ine(removed, 0) then () else ()
            end
    in
        drop_watches(left - 1, fd, table, iadd(i, 1))
    end

implement ingress_watch_tree(pf | w, root) = let
    val+ @WatcherOf(fd, table, paths, count, missed) = w
    val n = airlock_int(count)
    val () =
        if n >= 0 then
            drop_watches(n, fd, table, 0)
        else
            ()
    val () = buf_clear(paths)
    val () = count := 0
    val () = missed := 0
    prval () = fold@(w)
    (* without its trailing slash, so the paths built below match the tree's and the tabs' *)
    var clean: Buf = buf_make(iadd(buf_len(root), 1))
    val len = buf_len(root)
    val keep = (
        if igt(len, 1) andalso buf_byte_is(root, isub(len, 1), 47) then
            isub(len, 1)
        else
            len
    ): int
    val () = buf_append_at(clean, root, 0, keep)
    val () =
        if igt(keep, 0) then
            watch_below(pf | w, clean)
        else
            ()
in
    buf_free(clean)
end

(* ---- Decoding ------------------------------------------------------------------- *)

(* The directory of wd as a new terminated path, or None for an unknown or dropped wd. *)
fun dir_of_watch(w: !Watcher >> _, wd: int): Option_vt(Buf) = let
    val+ @WatcherOf(_, table, paths, count, _) = w
    val i = entry_of(table, count, wd)
    val r = (
        if ige(i, 0) then let
            val off = table_get(table, iadd(imul(i, ENTRY_WORDS), 1))
            val len = table_get(table, iadd(imul(i, ENTRY_WORDS), 2))
            var p: Buf = buf_make(iadd(len, 1))
            val () = buf_append_at(p, paths, off, len)
            val () = buf_terminate(p)
        in
            Some_vt(p)
        end else
            None_vt()
    ): Option_vt(Buf)
    prval () = fold@(w)
in
    r
end

(* The kernel removed the watch: its entry is forgotten. The first entry is the root of
   the tree: without it nothing more would be told. *)
fun forget_watch(w: !Watcher >> _, wd: int): void = let
    val+ @WatcherOf(_, table, _, count, missed) = w
    val i = entry_of(table, count, wd)
    val () =
        if ige(i, 0) then
            table_set(table, imul(i, ENTRY_WORDS), ~1)
        else
            ()
    val () =
        if ieq(i, 0) then
            missed := iadd(missed, 1)
        else
            ()
    prval () = fold@(w)
in
end

fun has_bit(mask: int, bit: int): bool = ine(anth_iand(mask, bit), 0)

(* The length of the zero padded name at off, at most len. *)
fun name_length{k:nat} .<k>. (left: int(k), b: !Buf, off: int, i: int): int =
    if left = 0 then
        i
    else if igt(buf_peek(b, iadd(off, i)), 0) then
        name_length(left - 1, b, off, iadd(i, 1))
    else
        i

(* Our own atomic writes go through a "<path>.tmp" file: those are not changes of the
   user's. *)
fun is_temporary(p: !Buf): bool = let
    val n = buf_len(p)
in
    ige(n, 4)
        andalso buf_byte_is(p, isub(n, 4), 46)
        andalso buf_byte_is(p, isub(n, 3), 116)
        andalso buf_byte_is(p, isub(n, 2), 109)
        andalso buf_byte_is(p, isub(n, 1), 112)
end

(* One record: a new directory is watched; the changed path, or None for a record that names
   none of the user's. *)
fun record_path(
    pf: !Ingress | w: !Watcher >> _,
    wd: int,
    mask: int,
    b: !Buf,
    off: int,
    len: int
): Option_vt(Buf) =
    if ilt(wd, 0) then
        None_vt()
    else if has_bit(mask, IN_IGNORED_BIT) then let
        val () = forget_watch(w, wd)
    in
        None_vt()
    end else
        case+ dir_of_watch(w, wd) of
        | ~None_vt() => None_vt()
        | ~Some_vt(dir) => let
                val bound = airlock_int(len)
                val n = (
                    if bound >= 0 then
                        name_length(bound, b, off, 0)
                    else
                        0
                ): int
                var name: Buf = buf_make(iadd(n, 1))
                val () = buf_append_at(name, b, off, n)
                val path = child_of(dir, name, n)
                val hidden = ieq(buf_peek(name, 0), 46)
                val () = buf_free(name)
                val () = buf_free(dir)
                val appeared = has_bit(mask, IN_CREATE_BIT) orelse has_bit(mask, IN_MOVED_TO_BIT)
                val () =
                    if not(hidden) andalso appeared andalso has_bit(mask, IN_ISDIR_BIT) then
                        watch_below(pf | w, path)
                    else
                        ()
            in
                if hidden orelse igt(1, n) orelse is_temporary(path) then let
                    val () = buf_free(path)
                in
                    None_vt()
                end else
                    Some_vt(path)
            end

fun word_at(b: !Buf, off: int): int =
    iadd(
        buf_peek(b, off),
        imul(
            256,
            iadd(
                buf_peek(b, iadd(off, 1)),
                imul(
                    256,
                    iadd(
                        buf_peek(b, iadd(off, 2)),
                        imul(256, anth_iand(buf_peek(b, iadd(off, 3)), 127))
                    )
                )
            )
        )
    )

(* The records of one read, from off to the end. *)
fun records{k,n:nat} .<k>. (
    pf: !Ingress | left: int(k),
    w: !Watcher >> _,
    b: !Buf,
    off: int,
    xs: Changes(n),
    n: int(n),
    lost: &bool >> _
): [m:nat] @(Changes(m), int(m)) =
    if left = 0 then
        @(xs, n)
    else if igt(iadd(off, EVENT_HEADER_BYTES), buf_len(b)) then
        @(xs, n)
    else let
        val wd = word_at(b, off)
        val mask = word_at(b, iadd(off, 4))
        val len = word_at(b, iadd(off, 12))
        val () =
            if has_bit(mask, IN_Q_OVERFLOW_BIT) then let
                (* a dropped change may be a new directory: it would stay unwatched *)
                val () = watch_missed(w)
            in
                lost := true
            end else
                ()
        val next = iadd(iadd(off, EVENT_HEADER_BYTES), len)
    in
        case+ record_path(pf | w, wd, mask, b, iadd(off, EVENT_HEADER_BYTES), len) of
        | ~None_vt() => records(pf | left - 1, w, b, next, xs, n, lost)
        | ~Some_vt(p) => records(pf | left - 1, w, b, next, ChangesCons(p, xs), n + 1, lost)
    end

fun poll_reads{k,n:nat} .<k>. (
    pf: !Ingress | left: int(k),
    w: !Watcher >> _,
    fd: int,
    b: &Buf >> _,
    xs: Changes(n),
    n: int(n),
    lost: &bool >> _
): [m:nat] @(Changes(m), int(m)) =
    if left = 0 then
        @(xs, n)
    else let
        val () = buf_clear(b)
        val got = fs_read(fd, buf_ptr(b), READ_BYTES)
    in
        if ile(got, 0) then
            @(xs, n)
        else if not(buf_set_len_checked(b, got)) then
            @(xs, n)
        else let
            val @(ys, m) = records(pf | READ_BYTES, w, b, 0, xs, n, lost)
        in
            poll_reads(pf | left - 1, w, fd, b, ys, m, lost)
        end
    end

implement ingress_watch_poll(pf | w) = let
    val fd = ingress_watch_fd(w)
    var lost: bool = false
in
    if ilt(fd, 0) then
        WatchReadOf(ChangesNil(), 0, false)
    else let
        var b: Buf = buf_make(READ_BYTES)
        val @(xs, n) = poll_reads(pf | READS_PER_POLL, w, fd, b, ChangesNil(), 0, lost)
        val () = buf_free(b)
    in
        WatchReadOf(xs, n, lost)
    end
end

(* ---- The unsaved copies --------------------------------------------------------- *)

macdef COPY_PATH_BYTES = 512

(* The length of the folder part of the first n bytes of p: up to its last '/'. *)
fun folder_length{k:nat} .<k>. (left: int(k), p: !Buf, i: int, last: int): int =
    if left = 0 then
        last
    else
        folder_length(left - 1, p, iadd(i, 1), if buf_byte_is(p, i, 47) then i else last)

(* The C string os wrote into raw, as a Buf of its length. *)
fun written_path(raw: !Buf): Buf = let
    val n = c_strlen(buf_cstr(raw))
    var path: Buf = buf_make(iadd(n, 8))
    val () = buf_push_cstr_range(path, buf_cstr(raw), 0, n)
in
    path
end

implement ingress_watch_copies(pf | w) = let
    var raw: Buf = buf_make(COPY_PATH_BYTES)
    (* any note's copy: asking for it also makes the folder *)
    val () = fs_vfs_path("x", buf_ptr(raw), isub(COPY_PATH_BYTES, 1))
    val copy = written_path(raw)
    val () = buf_free(raw)
    val n = airlock_int(buf_len(copy))
    val last = (if n >= 0 then folder_length(n, copy, 0, 0) else 0): int
    var root: Buf = buf_make(iadd(last, 1))
    val () = buf_append_at(root, copy, 0, last)
    val () = ingress_watch_tree(pf | w, root)
    val () = buf_free(root)
in
    buf_free(copy)
end

(* change holds exactly the bytes of name. *)
fun same_bytes{k:nat} .<k>. (left: int(k), a: !Buf, b: !Buf, i: int): bool =
    if left = 0 then
        true
    else if ieq(buf_peek(a, i), buf_peek(b, i)) then
        same_bytes(left - 1, a, b, iadd(i, 1))
    else
        false

fun same_path(change: !Buf, name: !Buf): bool = let
    val n = airlock_int(buf_len(name))
in
    if n > 0 then
        ieq(buf_len(change), n) andalso same_bytes(n, change, name, 0)
    else
        false
end

implement ingress_copy_of(path, change) = let
    val terminated = need_path_of(path)
    var raw: Buf = buf_make(COPY_PATH_BYTES)
    val () = fs_vfs_name(buf_cstr(terminated), buf_ptr(raw), isub(COPY_PATH_BYTES, 1))
    val () = buf_free(terminated)
    var name = written_path(raw)
    val () = buf_free(raw)
    val n = buf_len(name)
    val plain = same_path(change, name)
    val () = buf_push_cstr_range(name, ".base", 0, 5)
    val with_base = same_path(change, name)
    val base = igt(n, 0) andalso with_base
    val () = buf_free(name)
in
    plain orelse base
end
