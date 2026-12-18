(* The inotify side of watch.sats: watches added per directory, the event records decoded
   from the bytes the kernel writes (struct inotify_event: wd, mask, cookie and len as four
   32-bit words, then len bytes of the name, zero padded). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/watch.sats"
#include "ingress/ingress_door.hats"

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

(* A record is at least EVENT_HEADER_BYTES long: one read holds at most 1024 of them. *)
stadef RECORDS_PER_READ = 1024

macdef RECORDS_PER_READ = 1024
(* One poll reads at most this many buffers; the rest waits for the next one. *)
macdef READS_PER_POLL = 64

(* The changes of one poll: READS_PER_POLL reads of RECORDS_PER_READ records. *)
stadef CHANGES_MAX = 65536
stadef WATCH_LIMIT = 20000

macdef WATCH_LIMIT = 20000
macdef TREE_WALK_BUDGET = 1000000

(* The entries the table holds: only watch_one raises the count, and only below WATCH_LIMIT. *)
fun entry_count(count: int): [c:nat | c <= WATCH_LIMIT] int(c) = let
    val n = ingress_int(count)
in
    (* clamp: the count is raised only below WATCH_LIMIT, so it never leaves 0..WATCH_LIMIT *)
    if n < 0 then 0 else if n <= WATCH_LIMIT then n else WATCH_LIMIT
end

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

(* The word p (0 wd, 1 offset, 2 length) of entry i. *)
fun table_get{i,p:nat | i < WATCH_LIMIT; p < 3}(t: &Buf >> _, i: int(i), p: int(p)): I32 = let
    val () = buf_index_var(t)
    val k = 3 * i + p
    val () = bufn_reserve(t, 4 * k + 4)
    val v = bufn_get32(t, k)
    val () = buf_unindex_var(t)
in
    v
end

fun table_set{i,p:nat | i < WATCH_LIMIT; p < 3}(
    t: &Buf >> _,
    i: int(i),
    p: int(p),
    v: int
): void = let
    val () = buf_index_var(t)
    val k = 3 * i + p
    val () = bufn_reserve(t, 4 * k + 4)
    val () = bufn_set32(t, k, v)
in
    buf_unindex_var(t)
end

(* The entry of wd among the first count entries from i on, or ~1. *)
fun find_watch{c,i:nat | i <= c; c <= WATCH_LIMIT} .<c-i>. (
    count: int(c),
    table: &Buf >> _,
    wd: int,
    i: int(i)
): [r:int | ~1 <= r; r < c] int(r) =
    if i >= count then
        ~1
    else if ieq(table_get(table, i, 0), wd) then
        i
    else
        find_watch(count, table, wd, i + 1)

fun entry_of{c:nat | c <= WATCH_LIMIT}(
    table: &Buf >> _,
    count: int(c),
    wd: int
): [r:int | ~1 <= r; r < c] int(r) = find_watch(count, table, wd, 0)

(* Something escapes this watcher from now on. *)
fun watch_missed(w: !Watcher >> _): void = let
    val+ @WatcherOf(_, _, _, _, missed) = w
    val () = missed := 1
    prval () = fold@(w)
in
end

(* The entry of wd (the n-th when it is new) records dir as its path. *)
fun note_entry{n:nat | n < WATCH_LIMIT}(
    table: &Buf >> _,
    paths: &Buf >> _,
    count: &int >> _,
    n: int(n),
    wd: int,
    dir: !Buf
): void = let
    val found = entry_of(table, n, wd)
    val i = (if found >= 0 then found else n): [i:nat | i < WATCH_LIMIT] int(i)
    val () = table_set(table, i, 0, wd)
    val () = table_set(table, i, 1, buf_len(paths))
    val () = table_set(table, i, 2, buf_len(dir))
    val () = append_whole(paths, dir)
in
    if found < 0 then count := n + 1 else ()
end

(* true when the kernel watches dir and the table knows it. *)
fun add_watch{n:nat | n < WATCH_LIMIT}(
    fd: int,
    table: &Buf >> _,
    paths: &Buf >> _,
    count: &int >> _,
    n: int(n),
    dir: !Buf
): bool = let
    val wd = os_inotify_add_watch(fd, buf_cstr(dir), i2u(WATCH_MASK))
in
    if ige(wd, 0) then let
        val () = note_entry(table, paths, count, n, wd, dir)
    in
        true
    end else
        false
end

(* Watches the directory dir (a terminated path); a wd already known gets its new path. *)
fun watch_one(w: !Watcher >> _, dir: !Buf): void = let
    val+ @WatcherOf(fd, table, paths, count, missed) = w
    val n = entry_count(count)
    val added = (
        if ige(fd, 0) then (
            if n < WATCH_LIMIT then
                add_watch(fd, table, paths, count, n, dir)
            else
                false
        ) else
            false
    ): bool
    val () =
        if added then
            ()
        else let
            val () = missed := 1
        in
            println!("event=watch status=failed path=", buf_cstr(dir))
        end
    prval () = fold@(w)
in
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
                val child = child_of_name(dir, name)
                val () = buf_free(name)
            in
                push_subdirs(pf | left - 1, d, dir, PendingCons(child, stack))
            end
    end

(* Watches every directory on the stack and below; the budget bounds the walk (a tree that
   loops through links has no end of its own). *)
fun walk_tree{b,n:nat} .<b>. (
    pf: !Ingress | budget: Budget(b),
    w: !Watcher >> _,
    stack: Pending(n)
): void =
    case+ stack of
    | ~PendingNil() => ()
    | ~PendingCons(dir, rest) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = watch_missed(w)
                    val () = buf_free(dir)
                in
                    pending_free(rest)
                end
            | BudgetLeft() => let
                    val () = watch_one(w, dir)
                in
                    case+ ingress_dir_open(pf | buf_cstr(dir)) of
                    | ~None_vt() => let
                            val () = buf_free(dir)
                        in
                            walk_tree(pf | budget_spend(budget), w, rest)
                        end
                    | ~Some_vt(d) => let
                            val more = push_subdirs(pf | WATCH_LIMIT, d, dir, rest)
                            val () = ingress_dir_close(pf | d)
                            val () = buf_free(dir)
                        in
                            walk_tree(pf | budget_spend(budget), w, more)
                        end
                end
        )

fun watch_below(pf: !Ingress | w: !Watcher >> _, dir: !Buf): void =
    walk_tree(pf | budget_make(TREE_WALK_BUDGET), w, PendingCons(need_path_of(dir), PendingNil()))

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
    val v = ingress_int(fd)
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
fun drop_watches{c,i:nat | i <= c; c <= WATCH_LIMIT} .<c-i>. (
    count: int(c),
    fd: int,
    table: &Buf >> _,
    i: int(i)
): void =
    if i >= count then
        ()
    else let
        val wd = table_get(table, i, 0)
        val () =
            if wd < 0 then
                ()
            else let
                val removed = os_inotify_rm_watch(fd, wd)
                (* a watch the kernel already dropped (its directory is gone) cannot be removed *)
            in
                if ine(removed, 0) then () else ()
            end
    in
        drop_watches(count, fd, table, i + 1)
    end

(* The length of root without a trailing slash, so the paths built below match the tree's and
   the tabs' (a lone "/" stays). *)
fun slash_end{m:nat}{l:nat | l <= m}(b: !BufN(m), l: int(l)): [k:nat | k <= l] int(k) =
    if l > 1 then
        (if ieq(bufn_get(b, l - 1), 47) then l - 1 else l)
    else
        l

fun without_slash(root: !Buf): Buf = let
    val () = buf_index_borrow(root)
    val len = bufn_len(root)
    val keep = slash_end(root, len)
    var clean: Buf = buf_make(len + 1)
    val () = buf_append_range(clean, root, 0, keep)
    val () = buf_unindex_borrow(root)
in
    clean
end

implement ingress_watch_tree(pf | w, root) = let
    val+ @WatcherOf(fd, table, paths, count, missed) = w
    val n = entry_count(count)
    val () = drop_watches(n, fd, table, 0)
    val () = buf_clear(paths)
    val () = count := 0
    val () = missed := 0
    prval () = fold@(w)
    var clean: Buf = without_slash(root)
    val () =
        if buf_len(clean) > 0 then
            watch_below(pf | w, clean)
        else
            ()
in
    buf_free(clean)
end

(* ---- Decoding ------------------------------------------------------------------- *)

(* The held bytes of paths, from off, len of them, as a new terminated path. *)
fun span_path{m:nat | m <= SZ_MAX}{h:nat | h <= m}(
    paths: !BufN(m),
    held: int(h),
    off: I32,
    len: I32
): Option_vt(Buf) =
    if off >= 0 then (
        if len >= 0 then (
            if len <= held - off then let
                var p: Buf = buf_make(len + 1)
                val () = buf_append_range(p, paths, off, len)
                val () = buf_terminate(p)
            in
                Some_vt(p)
            end else
                None_vt()
        ) else
            None_vt()
    ) else
        None_vt()

(* The path of entry i, from the bytes of paths its table words name. Words the table never
   wrote (outside what paths holds: the Watcher face keeps them as plain words) name no path. *)
fun stored_path{i:nat | i < WATCH_LIMIT}(
    table: &Buf >> _,
    paths: !Buf,
    i: int(i)
): Option_vt(Buf) = let
    val off = table_get(table, i, 1)
    val len = table_get(table, i, 2)
    val () = buf_index_borrow(paths)
    val r = span_path(paths, bufn_len(paths), off, len)
    val () = buf_unindex_borrow(paths)
in
    r
end

(* The directory of wd as a new terminated path, or None for an unknown or dropped wd. *)
fun dir_of_watch(w: !Watcher >> _, wd: int): Option_vt(Buf) = let
    val+ @WatcherOf(_, table, paths, count, _) = w
    val n = entry_count(count)
    val i = entry_of(table, n, wd)
    val r = (
        if i >= 0 then
            stored_path(table, paths, i)
        else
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
    val n = entry_count(count)
    val i = entry_of(table, n, wd)
    val () = if i >= 0 then table_set(table, i, 0, ~1) else ()
    val () = if i = 0 then missed := 1 else ()
    prval () = fold@(w)
in
end

fun has_bit(mask: int, bit: int): bool = ine(anth_iand(mask, bit), 0)

(* The length of the zero padded name in the used bytes at s: up to the first zero. *)
fun name_length{m:nat | m <= SZ_MAX}{s,u,i:nat | s + u <= m; i <= u} .<u-i>. (
    b: !BufN(m),
    s: int(s),
    u: int(u),
    i: int(i)
): [n:nat | n <= u] int(n) =
    if i >= u then
        i
    else if bufn_get(b, s + i) > 0 then
        name_length(b, s, u, i + 1)
    else
        i

(* Our own atomic writes go through a "<path>.tmp" file: those are not changes of the
   user's. *)
fun is_temporary(p: !Buf): bool = let
    val n = buf_len(p)
in
    if n >= 4 then
        buf_byte_is(p, n - 4, 46)
            andalso buf_byte_is(p, n - 3, 116)
            andalso buf_byte_is(p, n - 2, 109)
            andalso buf_byte_is(p, n - 1, 112)
    else
        false
end

(* The directory dir of a record whose name is the n bytes at s: a new directory is watched;
   the changed path, or None for a record that names none of the user's. *)
fun named_path{m:nat | m <= SZ_MAX}{s,n:nat | s + n <= m}(
    pf: !Ingress | w: !Watcher >> _,
    mask: int,
    dir: !Buf,
    b: !BufN(m),
    s: int(s),
    n: int(n)
): Option_vt(Buf) = let
    val path = child_of(dir, b, s, n)
    val hidden = (if n > 0 then ieq(bufn_get(b, s), 46) else false): bool
    val appeared = has_bit(mask, IN_CREATE_BIT) orelse has_bit(mask, IN_MOVED_TO_BIT)
    val () =
        if not(hidden) andalso appeared andalso has_bit(mask, IN_ISDIR_BIT) then
            watch_below(pf | w, path)
        else
            ()
in
    if hidden orelse n < 1 orelse is_temporary(path) then let
        val () = buf_free(path)
    in
        None_vt()
    end else
        Some_vt(path)
end

(* One record: u bytes of it lie in the read, from s. *)
fun record_path{m:nat | m <= SZ_MAX}{s,u:nat | s + u <= m}(
    pf: !Ingress | w: !Watcher >> _,
    wd: int,
    mask: int,
    b: !BufN(m),
    s: int(s),
    u: int(u)
): Option_vt(Buf) =
    if has_bit(mask, IN_IGNORED_BIT) then let
        val () = forget_watch(w, wd)
    in
        None_vt()
    end else
        case+ dir_of_watch(w, wd) of
        | ~None_vt() => None_vt()
        | ~Some_vt(dir) => let
                val p = named_path(pf | w, mask, dir, b, s, name_length(b, s, u, 0))
                val () = buf_free(dir)
            in
                p
            end

(* The 32-bit word at o, little-endian, without its top bit: the kernel's ids, masks and
   lengths all fit 31 bits. *)
fun word_at{m:nat | m <= SZ_MAX}{o:nat | o + 4 <= m}(
    b: !BufN(m),
    o: int(o)
): [w:nat | w < 2147483648] int(w) =
    bufn_get(b, o)
        + 256 * (bufn_get(b, o + 1) + 256 * (bufn_get(b, o + 2) + 256 * (bufn_get(b, o + 3) % 128)))

(* The records of one read, from off to the end (stop). A record whose name runs past the
   end is the last. *)
fun records{m,e,k,n,o:nat | e <= m; m <= SZ_MAX; o <= e; n + k <= CHANGES_MAX} .<k>. (
    pf: !Ingress | left: int(k),
    w: !Watcher >> _,
    b: !BufN(m),
    stop: int(e),
    off: int(o),
    xs: Changes(n),
    n: int(n),
    lost: &bool >> _
): [r:nat | r <= n + k] @(Changes(r), int(r)) =
    if left = 0 then
        @(xs, n)
    else if off + EVENT_HEADER_BYTES > stop then
        @(xs, n)
    else let
        val wd = word_at(b, off)
        val mask = word_at(b, off + 4)
        val len = word_at(b, off + 12)
        val () =
            if has_bit(mask, IN_Q_OVERFLOW_BIT) then let
                (* a dropped change may be a new directory: it would stay unwatched *)
                val () = watch_missed(w)
            in
                lost := true
            end else
                ()
        val start = off + EVENT_HEADER_BYTES
        val room = stop - start
        val used = (if len <= room then len else room): [u:nat | u <= e - (o + 16)] int(u)
    in
        case+ record_path(pf | w, wd, mask, b, start, used) of
        | ~None_vt() =>
            if len <= room then
                records(pf | left - 1, w, b, stop, start + len, xs, n, lost)
            else
                @(xs, n)
        | ~Some_vt(p) =>
            if len <= room then
                records(pf | left - 1, w, b, stop, start + len, ChangesCons(p, xs), n + 1, lost)
            else
                @(ChangesCons(p, xs), n + 1)
    end

(* The records of the bytes one read left in b. *)
fun read_records{n:nat | n + RECORDS_PER_READ <= CHANGES_MAX}(
    pf: !Ingress | w: !Watcher >> _,
    b: &Buf >> _,
    xs: Changes(n),
    n: int(n),
    lost: &bool >> _
): [r:nat | r <= n + RECORDS_PER_READ] @(Changes(r), int(r)) = let
    val () = buf_index_var(b)
    val stop = bufn_len(b)
    val r = records(pf | RECORDS_PER_READ, w, b, stop, 0, xs, n, lost)
    val () = buf_unindex_var(b)
in
    r
end

fun poll_reads{k,n:nat | n + RECORDS_PER_READ * k <= CHANGES_MAX} .<k>. (
    pf: !Ingress | left: int(k),
    w: !Watcher >> _,
    fd: int,
    b: &Buf >> _,
    xs: Changes(n),
    n: int(n),
    lost: &bool >> _
): [r:nat | r <= n + RECORDS_PER_READ * k] @(Changes(r), int(r)) =
    if left = 0 then
        @(xs, n)
    else let
        val () = buf_clear(b)
        val got = ingress_int(fs_read(fd, buf_ptr(b), READ_BYTES))
    in
        if got <= 0 then
            @(xs, n)
        else if got <= READ_BYTES then let
            val () = buf_extend(b, got)
            val @(ys, m) = read_records(pf | w, b, xs, n, lost)
        in
            poll_reads(pf | left - 1, w, fd, b, ys, m, lost)
        end else
            @(xs, n)
    end

implement ingress_watch_poll(pf | w) = let
    val fd = ingress_watch_fd(w)
    var lost: bool = false
in
    if fd < 0 then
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

(* The length of the folder part of the first l bytes of b: up to its last '/'. *)
fun folder_length{m:nat | m <= SZ_MAX}{l,i,s:nat | l <= m; i <= l; s <= l} .<l-i>. (
    b: !BufN(m),
    l: int(l),
    i: int(i),
    last: int(s)
): [r:nat | r <= l] int(r) =
    if i >= l then
        last
    else if ieq(bufn_get(b, i), 47) then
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
    var raw: Buf = buf_make(COPY_PATH_BYTES)
    (* any note's copy: asking for it also makes the folder *)
    val () = fs_vfs_path("x", buf_ptr(raw), COPY_PATH_BYTES - 1)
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
        ieq(buf_len(change), n) andalso buf_range_eq(change, 0, name, 0, n)
    else
        false
end

implement ingress_copy_of(path, change) = let
    val terminated = need_path_of(path)
    var name: Buf = buf_make(COPY_PATH_BYTES)
    val () = fs_vfs_name(buf_cstr(terminated), buf_ptr(name), COPY_PATH_BYTES - 1)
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
