(* os/change_watch.sats over inotify: watches added per directory, the event records decoded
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
staload "os/answers.sats"
staload "os/change_watch.sats"
staload "os/changes.sats"
staload "os/files.sats"
staload "os/wake.sats"
staload "os_posix/descriptor.sats"
staload "os_linux/watch_state.sats"
staload "os_linux/inotify_c.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
#include "foundation/checked_ix.hats"
#include "foundation/child_path.hats"
#include "mem_array.hats"

(* Linux ABI values (sys/inotify.h). *)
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

(* The most directories watched at once. The entries of one directory have a limit of their own
   (DIR_ENTRIES_MAX): most are files, which take no slot. *)
macdef WATCH_LIMIT = 20000
(* The most directories walked. The subdirectories of one directory can use it up: the walk then ends
   as cut (watch_cut), long after the table is full. *)
macdef TREE_WALK_BUDGET = 1000000

(* ---- inotify ----------------------------------------------------------------------- *)

(* IN_NONBLOCK and IN_CLOEXEC (sys/inotify.h). *)
macdef INOTIFY_NONBLOCK_CLOEXEC = 526336

(* A descriptor whose reads do not wait. *)
fn inotify_open():<!wrt> FdRead = count_or_none(int_word(os_inotify_init(INOTIFY_NONBLOCK_CLOEXEC)))

(* The watch of the directory at path, or ~1. *)
fn inotify_watch(fd: Fd, path: string, mask: uint):<!wrt> [r:int | r >= ~1] int(r) =
    count_or_none(int_word(os_inotify_add_watch(fd, path, mask)))

fn inotify_unwatch(fd: Fd, wd: Fd):<!wrt> Effected =
    zero_is_done(int_word(os_inotify_rm_watch(fd, wd)))

(* The bytes of the records waiting, or ~1 (none waits, or the read failed). *)
fn inotify_read{c,n:nat | n <= c}(
    fd: Fd,
    b: !BufN(c),
    n: int(n)
):<!wrt> [r:int | ~1 <= r; r <= n] int(r) = let
    val got = count_or_none(int_word(g0int2int_ssize_int(os_read(fd, bufn_ptr(b), i2sz(n)))))
in
    if got <= n then got else ~1
end

(* ---- The table of the watched directories ------------------------------------------ *)

(* A watch the kernel numbered. *)
typedef WatchId = [w:nat] int(w)

macdef FIRST_SLOTS = 8
macdef NO_ENTRY = @{wd = ~1, offset = 0, length = 0}

fun table_make(slots: natLte(WATCH_LIMIT)): WatchTable(0) =
    WatchTableOf(mem_array_make_elt<WatchEntry>(i2sz(slots), NO_ENTRY), slots, 0)

fun table_free{c:nat}(t: WatchTable(c)): void = let
    val+ ~WatchTableOf(entries, slots, _) = t
in
    mem_array_free<WatchEntry>(entries, i2sz(slots))
end

fun table_count{c:nat}(t: !WatchTable(c)): [c <= WATCH_LIMIT] int(c) = let
    val+ WatchTableOf(_, _, count) = t
in
    count
end

fun table_entry{c,i:nat | i < c}(t: !WatchTable(c), i: int(i)): WatchEntry = let
    val+ WatchTableOf(entries, _, _) = t
in
    arrayptr_get_at_gint<WatchEntry>(entries, i)
end

fun table_set{c,i:nat | i < c}(t: !WatchTable(c), i: int(i), e: WatchEntry): void = let
    val+ WatchTableOf(entries, _, _) = t
in
    arrayptr_set_at_gint<WatchEntry>(entries, i, e)
end

(* The watch of entry i is gone. *)
fun table_forget{c,i:nat | i < c}(t: !WatchTable(c), i: int(i)): void = let
    val e = table_entry(t, i)
in
    table_set(t, i, @{wd = ~1, offset = e.offset, length = e.length})
end

(* The slots after a full table of m: twice as many, up to WATCH_LIMIT. *)
fun more_slots{m:nat | m < WATCH_LIMIT}(m: int(m)): [k:int | m < k; k <= WATCH_LIMIT] int(k) =
    if m < FIRST_SLOTS then
        FIRST_SLOTS
    else if 2 * m <= WATCH_LIMIT then
        2 * m
    else
        WATCH_LIMIT

(* The table with e behind its c entries. *)
fun table_push{c:nat | c < WATCH_LIMIT}(t: WatchTable(c), e: WatchEntry): WatchTable(c + 1) = let
    val+ ~WatchTableOf(entries, slots, count) = t
in
    if count < slots then let
        val () = arrayptr_set_at_gint<WatchEntry>(entries, count, e)
    in
        WatchTableOf(entries, slots, count + 1)
    end else let
        val more = more_slots(slots)
        val grown = mem_array_grow<WatchEntry>(entries, i2sz(slots), i2sz(more), NO_ENTRY)
        val () = arrayptr_set_at_gint<WatchEntry>(grown, count, e)
    in
        WatchTableOf(grown, more, count + 1)
    end
end

(* The table without its entries; the slots stay. *)
fun table_clear{c:nat}(t: WatchTable(c)): WatchTable(0) = let
    val+ ~WatchTableOf(entries, slots, _) = t
in
    WatchTableOf(entries, slots, 0)
end

(* The entry of wd among the entries from i on, or ~1. *)
fun find_watch{c,i:nat | i <= c; c <= WATCH_LIMIT} .<c-i>. (
    count: int(c),
    table: !WatchTable(c),
    wd: WatchId,
    i: int(i)
): [r:int | ~1 <= r; r < c] int(r) =
    if i >= count then
        ~1
    else let
        val e = table_entry(table, i)
    in
        if e.wd = wd then
            i
        else
            find_watch(count, table, wd, i + 1)
    end

fun entry_of{c:nat | c <= WATCH_LIMIT}(
    table: !WatchTable(c),
    wd: WatchId
): [r:int | ~1 <= r; r < c] int(r) = find_watch(table_count(table), table, wd, 0)

(* What a watcher that covered cover still covers once something escaped it. *)
fun cover_missed(cover: WatchCover): WatchCover =
    case+ cover of
    | WatchAll() => WatchMissedSome()
    | WatchMissedSome() => WatchMissedSome()
    | WatchTableFull() => WatchTableFull()
    | WatchKernelFull() => WatchKernelFull()

(* Something escapes this watcher from now on. *)
fun watch_missed(w: !Watcher >> _): void = let
    val+ @WatcherOf(_, _, _, missed) = w
    val () = missed := cover_missed(missed)
    prval () = fold@(w)
in
end

(* The watcher does not cover the whole tree: the line every refused outside value gets
   (ingress_reject). *)
fun tell_incomplete(e: IngressError): void =
    println!(
        "event=ingress kind=watch status=rejected reason=",
        ingress_error_name(e),
        " fallback=watch_incomplete"
    )

(* A directory of the tree was not listed, or not to its end: logged with the reason. *)
fun watch_cut(w: !Watcher >> _, e: IngressError): void = let
    val () = tell_incomplete(e)
in
    watch_missed(w)
end

(* The table takes no directory more: logged when it is met first, not for each directory left out. *)
fun watch_full(w: !Watcher >> _): void = let
    val+ @WatcherOf(_, _, _, missed) = w
    val before = missed
    val () = missed := WatchTableFull()
    prval () = fold@(w)
in
    case+ before of
    | WatchAll() => tell_incomplete(IngressTooLarge())
    | WatchMissedSome() => tell_incomplete(IngressTooLarge())
    | WatchKernelFull() => tell_incomplete(IngressTooLarge())
    | WatchTableFull() => ()
end

(* The kernel gives no watch more: logged when it is met first. *)
fun watch_kernel_full(w: !Watcher >> _): void = let
    val+ @WatcherOf(_, _, _, missed) = w
    val before = missed
    val () = missed := WatchKernelFull()
    prval () = fold@(w)
in
    case+ before of
    | WatchAll() => println!("event=watch status=incomplete reason=kernel_limit")
    | WatchMissedSome() => println!("event=watch status=incomplete reason=kernel_limit")
    | WatchTableFull() => println!("event=watch status=incomplete reason=kernel_limit")
    | WatchKernelFull() => ()
end

(* The entry of wd (a new one when the table has none) records dir as its path. *)
fun note_entry{c:nat | c < WATCH_LIMIT}(
    table: WatchTable(c),
    paths: &Buf >> _,
    wd: WatchId,
    dir: !Buf
): [d:nat | d <= WATCH_LIMIT] WatchTable(d) = let
    val found = entry_of(table, wd)
    val e: WatchEntry = @{wd = wd, offset = buf_len(paths), length = buf_len(dir)}
    val () = append_whole(paths, dir)
in
    if found >= 0 then let
        val () = table_set(table, found, e)
    in
        table
    end else
        table_push(table, e)
end

(* Whether the kernel watches a directory and the table knows it: it does not when the kernel refused
   the watch, or when the table has no room. *)
datatype WatchAdded =
    | WatchTaken
    | WatchNotTaken
    | WatchNoRoom

(* The watch of dir, noted in the table. *)
fun add_watch{c:nat | c < WATCH_LIMIT}(
    fd: Fd,
    table: WatchTable(c),
    paths: &Buf >> _,
    dir: !Buf
): [d:nat | d <= WATCH_LIMIT] @(WatchTable(d), WatchAdded) = let
    val wd = inotify_watch(fd, buf_cstr(dir), i2u(WATCH_MASK))
in
    if wd >= 0 then let
        val noted = note_entry(table, paths, wd, dir)
    in
        @(noted, WatchTaken())
    end else
        @(table, WatchNotTaken())
end

(* The same for a table that may be full. *)
fun try_watch{c:nat | c <= WATCH_LIMIT}(
    fd: Fd,
    table: WatchTable(c),
    paths: &Buf >> _,
    dir: !Buf
): [d:nat | d <= WATCH_LIMIT] @(WatchTable(d), WatchAdded) =
    if table_count(table) < WATCH_LIMIT then
        add_watch(fd, table, paths, dir)
    else
        @(table, WatchNoRoom())

(* ---- The listing of a directory ------------------------------------------------------ *)

(* An entry whose kind the directory does not report is asked of the file system by its full path. *)
datavtype Listed =
    | ListedEnd of ()
    | ListedFile of ()
    | ListedDir of ()
    | ListedFailed of IngressError

fun next_listed(handle: ptr, dir: !Buf, name: &Buf >> _): Listed = let
    val () = buf_index_var(name)
    val () = bufn_reserve(name, DIR_NAME_BYTES)
    val room = bufn_capacity(name)
    val entry = dir_next_entry(handle, name, room)
    val () = buf_unindex_var(name)
    val () = buf_trim_nul(name)
in
    case+ entry of
    | ~DirNextEnd() => ListedEnd()
    | ~DirNextFailed(e) => ListedFailed(e)
    | ~DirNextSub() => ListedDir()
    | ~DirNextFile() => ListedFile()
    | ~DirNextUnknown() => let
            val full = child_of_name(dir, name)
            val sub = path_is_dir(buf_cstr(full))
            val () = buf_free(full)
        in
            if sub then ListedDir() else ListedFile()
        end
end

(* What the walk watches after a directory: what is below it and the others, only the others, or
   nothing more. *)
datatype WatchNext =
    | WatchOn
    | WatchPast
    | WatchStop

(* This directory (a terminated path) is not watched. *)
fun watch_failed(w: !Watcher >> _, dir: !Buf): void = let
    val () = watch_missed(w)
in
    println!("event=watch status=failed path=", buf_cstr(dir))
end

(* The kernel refused to watch dir. A watch needs the right to read the directory, as opening it does:
   one that opens is there and may be read, so what it lacks is a free watch, as the directories after
   it do. One that does not open is left out alone, with what is below it. *)
fun watch_refused(w: !Watcher >> _, dir: !Buf): WatchNext = let
    var handle: ptr?
in
    case+ open_dir(buf_cstr(dir), handle) of
    | ~DirIsOpen() => let
            val () = dir_close(handle)
            val () = watch_kernel_full(w)
        in
            WatchStop()
        end
    | ~DirIsAbsent() => let
            val () = watch_failed(w, dir)
        in
            WatchPast()
        end
    | ~DirNotOpened(e) => let
            val () = watch_failed(w, dir)
            val () = watch_cut(w, e)
        in
            WatchPast()
        end
end

(* Watches the directory dir (a terminated path); a wd already known gets its new path. *)
fun watch_one(w: !Watcher >> _, fd: Fd, dir: !Buf): WatchNext = let
    val+ @WatcherOf(_, table, paths, _) = w
    val @(noted, added) = try_watch(fd, table, paths, dir)
    val () = table := noted
    prval () = fold@(w)
in
    case+ added of
    | WatchTaken() => WatchOn()
    | WatchNotTaken() => watch_refused(w, dir)
    | WatchNoRoom() => let
            val () = watch_full(w)
        in
            WatchStop()
        end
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

(* A listing read up to the limit: the next entry, if there is one, and those after it are not looked
   at, and the watcher then missed something. *)
fun listing_ends(w: !Watcher >> _, handle: ptr, dir: !Buf): void = let
    var name = buf_make(DIR_NAME_BYTES)
    val entry = next_listed(handle, dir, name)
    val () = buf_free(name)
in
    case+ entry of
    | ~ListedEnd() => ()
    | ~ListedFailed(e) => watch_cut(w, e)
    | ~ListedFile() => watch_cut(w, IngressTooLarge())
    | ~ListedDir() => watch_cut(w, IngressTooLarge())
end

(* The subdirectories of an open directory, put on the stack. Those a listing that broke off, or that
   is longer than the limit, did not tell of stay unwatched: the watcher then missed something. *)
fun push_subdirs{k,n:nat} .<k>. (
    left: int(k),
    w: !Watcher >> _,
    handle: ptr,
    dir: !Buf,
    stack: Pending(n)
): [m:nat] Pending(m) =
    if left = 0 then let
        val () = listing_ends(w, handle, dir)
    in
        stack
    end else let
        var name = buf_make(DIR_NAME_BYTES)
        val entry = next_listed(handle, dir, name)
    in
        case+ entry of
        | ~ListedEnd() => let
                val () = buf_free(name)
            in
                stack
            end
        | ~ListedFailed(e) => let
                val () = buf_free(name)
                val () = watch_cut(w, e)
            in
                stack
            end
        | ~ListedFile() => let
                val () = buf_free(name)
            in
                push_subdirs(left - 1, w, handle, dir, stack)
            end
        | ~ListedDir() =>
            if buf_peek(name, 0) = 46 then let
                val () = buf_free(name)
            in
                push_subdirs(left - 1, w, handle, dir, stack)
            end else let
                val child = child_of_name(dir, name)
                val () = buf_free(name)
            in
                push_subdirs(left - 1, w, handle, dir, PendingCons(child, stack))
            end
    end

(* The stack with the subdirectories of dir on it. *)
fun subdirs_after{n:nat}(w: !Watcher >> _, dir: Buf, stack: Pending(n)): [m:nat] Pending(m) = let
    var handle: ptr?
in
    case+ open_dir(buf_cstr(dir), handle) of
    | ~DirIsAbsent() => let
            val () = buf_free(dir)
        in
            stack
        end
    | ~DirNotOpened(e) => let
            (* what is below it stays unwatched *)
            val () = watch_cut(w, e)
            val () = buf_free(dir)
        in
            stack
        end
    | ~DirIsOpen() => let
            val more = push_subdirs(DIR_ENTRIES_MAX, w, handle, dir, stack)
            val () = dir_close(handle)
            val () = buf_free(dir)
        in
            more
        end
end

(* Watches every directory on the stack and below; the budget bounds the walk (a tree that
   loops through links has no end of its own). *)
fun walk_tree{b,n:nat} .<b>. (
    budget: Budget(b),
    w: !Watcher >> _,
    fd: Fd,
    stack: Pending(n)
): void =
    case+ stack of
    | ~PendingNil() => ()
    | ~PendingCons(dir, rest) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = watch_cut(w, IngressTooLarge())
                    val () = buf_free(dir)
                in
                    pending_free(rest)
                end
            | BudgetLeft() =>
                case+ watch_one(w, fd, dir) of
                | WatchOn() => let
                        val more = subdirs_after(w, dir, rest)
                    in
                        walk_tree(budget_spend(budget), w, fd, more)
                    end
                | WatchPast() => let
                        val () = buf_free(dir)
                    in
                        walk_tree(budget_spend(budget), w, fd, rest)
                    end
                | WatchStop() => let
                        val () = buf_free(dir)
                    in
                        pending_free(rest)
                    end
        )

fun watch_below(w: !Watcher >> _, fd: Fd, dir: !Buf): void =
    walk_tree(budget_make(TREE_WALK_BUDGET), w, fd, PendingCons(need_path_of(dir), PendingNil()))

implement change_watch_open() = let
    val fd = inotify_open()
    val () =
        if fd < 0 then
            println!("event=watch status=unavailable reason=inotify_init")
        else
            ()
in
    WatcherOf(fd, table_make(FIRST_SLOTS), buf_make(256), WatchAll())
end

implement change_watch_idle() = WatcherOf(~1, table_make(0), buf_make(1), WatchAll())

implement change_watch_close(w) = let
    val+ ~WatcherOf(fd, table, paths, _) = w
    val () =
        if fd >= 0 then
            (* no action: the descriptor is gone either way *)
            seen_int(int_word(os_close(fd)))
        else
            ()
    val () = table_free(table)
in
    buf_free(paths)
end

(* The descriptor, ~1 for an idle watcher. *)
fun watch_fd(w: !Watcher): FdRead = let
    val+ WatcherOf(fd, _, _, _) = w
in
    fd
end

implement change_watch_wake(w) = watch_fd(w)

implement change_watch_complete(w) = let
    val+ WatcherOf(fd, table, _, missed) = w
in
    case+ missed of
    | WatchAll() => fd >= 0 andalso table_count(table) > 0
    | WatchMissedSome() => false
    | WatchTableFull() => false
    | WatchKernelFull() => false
end

(* The watches are removed one by one: the descriptor stays, as the event loop sleeps on
   it (a closed one would silently leave its epoll set). *)
fun drop_watches{c,i:nat | i <= c; c <= WATCH_LIMIT} .<c-i>. (
    count: int(c),
    fd: Fd,
    table: !WatchTable(c),
    i: int(i)
): void =
    if i >= count then
        ()
    else let
        val e = table_entry(table, i)
        val wd = e.wd
        val () =
            if wd < 0 then
                ()
            else
                (* a watch the kernel already dropped (its directory is gone) cannot be removed *)
                effect_free(inotify_unwatch(fd, wd))
    in
        drop_watches(count, fd, table, i + 1)
    end

(* The length of root without a trailing slash, so the paths built below match the tree's and
   the tabs' (a lone "/" stays). *)
fun slash_end{m:nat}{l:nat | l <= m}(b: !BufN(m), l: int(l)): [k:nat | k <= l] int(k) =
    if l > 1 then
        (if bufn_get(b, l - 1) = 47 then l - 1 else l)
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

fun watch_instead(w: !Watcher >> _, fd: Fd, root: !Buf): void = let
    val+ @WatcherOf(_, table, paths, missed) = w
    val () = drop_watches(table_count(table), fd, table, 0)
    val () = table := table_clear(table)
    val () = buf_clear(paths)
    val () = missed := WatchAll()
    prval () = fold@(w)
    var clean: Buf = without_slash(root)
    val () =
        if buf_len(clean) > 0 then
            watch_below(w, fd, clean)
        else
            ()
in
    buf_free(clean)
end

(* A watcher without a descriptor watches nothing and never did; change_watch_open told it. *)
implement change_watch_tree(w, root) = let
    val fd = watch_fd(w)
in
    if fd >= 0 then watch_instead(w, fd, root) else ()
end

(* ---- Decoding ------------------------------------------------------------------- *)

(* The held bytes of paths, from off, len of them, as a new terminated path. *)
fun span_path{m:nat | m <= SZ_MAX}{h:nat | h <= m}(
    paths: !BufN(m),
    held: int(h),
    off: Sz,
    len: Sz
): Option_vt(Buf) =
    if off + len <= held then let
        var p: Buf = buf_make(len + 1)
        val () = buf_append_range(p, paths, off, len)
        val () = buf_terminate(p)
    in
        Some_vt(p)
    end else
        None_vt()

(* The path of an entry, from the bytes of paths it names. Bytes outside what paths holds (the
   table's type does not tie the two together) name no path. *)
fun stored_path(e: WatchEntry, paths: !Buf): Option_vt(Buf) = let
    val () = buf_index_borrow(paths)
    val r = span_path(paths, bufn_len(paths), e.offset, e.length)
    val () = buf_unindex_borrow(paths)
in
    r
end

(* The directory of wd as a new terminated path, or None for an unknown or dropped wd. *)
fun dir_of_watch(w: !Watcher, wd: WatchId): Option_vt(Buf) = let
    val+ WatcherOf(_, table, paths, _) = w
    val i = entry_of(table, wd)
in
    if i >= 0 then
        stored_path(table_entry(table, i), paths)
    else
        None_vt()
end

(* The kernel removed the watch: its entry is forgotten. The first entry is the root of
   the tree: without it nothing more would be told. *)
fun forget_watch(w: !Watcher >> _, wd: WatchId): void = let
    val+ @WatcherOf(_, table, _, missed) = w
    val i = entry_of(table, wd)
    val () = if i >= 0 then table_forget(table, i) else ()
    val () =
        if i = 0 then
            missed := cover_missed(missed)
        else
            ()
    prval () = fold@(w)
in
end

(* What happened, as the bits of a record's mask (word_at). *)
typedef EventMask = [m:nat | m < 2147483648] int(m)

fun has_bit(mask: EventMask, bit: EventMask): bool = anth_bit(mask, bit) <> 0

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
    w: !Watcher >> _,
    fd: Fd,
    mask: EventMask,
    dir: !Buf,
    b: !BufN(m),
    s: int(s),
    n: int(n)
): Option_vt(Buf) = let
    val path = child_of(dir, b, s, n)
    val hidden = (if n > 0 then bufn_get(b, s) = 46 else false): bool
    val appeared = has_bit(mask, IN_CREATE_BIT) orelse has_bit(mask, IN_MOVED_TO_BIT)
    val () =
        if not(hidden) andalso appeared andalso has_bit(mask, IN_ISDIR_BIT) then
            watch_below(w, fd, path)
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
    w: !Watcher >> _,
    fd: Fd,
    wd: WatchId,
    mask: EventMask,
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
                val p = named_path(w, fd, mask, dir, b, s, name_length(b, s, u, 0))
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
    left: int(k),
    w: !Watcher >> _,
    fd: Fd,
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
        case+ record_path(w, fd, wd, mask, b, start, used) of
        | ~None_vt() =>
            if len <= room then
                records(left - 1, w, fd, b, stop, start + len, xs, n, lost)
            else
                @(xs, n)
        | ~Some_vt(p) =>
            if len <= room then
                records(left - 1, w, fd, b, stop, start + len, ChangesCons(p, xs), n + 1, lost)
            else
                @(ChangesCons(p, xs), n + 1)
    end

(* The records of the bytes one read left in b. *)
fun read_records{n:nat | n + RECORDS_PER_READ <= CHANGES_MAX}(
    w: !Watcher >> _,
    fd: Fd,
    b: &Buf >> _,
    xs: Changes(n),
    n: int(n),
    lost: &bool >> _
): [r:nat | r <= n + RECORDS_PER_READ] @(Changes(r), int(r)) = let
    val () = buf_index_var(b)
    val stop = bufn_len(b)
    val r = records(RECORDS_PER_READ, w, fd, b, stop, 0, xs, n, lost)
    val () = buf_unindex_var(b)
in
    r
end

fun poll_reads{k,n:nat | n + RECORDS_PER_READ * k <= CHANGES_MAX} .<k>. (
    left: int(k),
    w: !Watcher >> _,
    fd: Fd,
    b: &Buf >> _,
    xs: Changes(n),
    n: int(n),
    lost: &bool >> _
): [r:nat | r <= n + RECORDS_PER_READ * k] @(Changes(r), int(r)) =
    if left = 0 then
        @(xs, n)
    else let
        val () = buf_clear(b)
        val () = buf_index_var(b)
        val () = bufn_reserve(b, READ_BYTES)
        val got = inotify_read(fd, b, READ_BYTES)
        val () = buf_unindex_var(b)
    in
        if got <= 0 then
            @(xs, n)
        else let
            val () = buf_extend(b, got)
            val @(ys, m) = read_records(w, fd, b, xs, n, lost)
        in
            poll_reads(left - 1, w, fd, b, ys, m, lost)
        end
    end

implement change_watch_poll(w) = let
    val fd = watch_fd(w)
    var lost: bool = false
in
    if fd < 0 then
        WatchReadOf(ChangesNil(), 0, false)
    else let
        var b: Buf = buf_make(READ_BYTES)
        val @(xs, n) = poll_reads(READS_PER_POLL, w, fd, b, ChangesNil(), 0, lost)
        val () = buf_free(b)
    in
        WatchReadOf(xs, n, lost)
    end
end
