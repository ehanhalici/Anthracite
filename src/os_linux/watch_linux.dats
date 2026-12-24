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

(* The changes of a directory that are asked for: a file written, moved or removed, and a new name. *)
macdef CHANGES_MASK =
    IN_CLOSE_WRITE lor IN_MOVED_FROM lor IN_MOVED_TO lor IN_CREATE lor IN_DELETE lor IN_ONLYDIR

(* What a watch is asked for. The path of the root may go through symbolic links, and names it only as long
   as each name in it stays; a directory below the root is one the listing calls so, which no link is. *)
datatype WatchAsked =
    | AskRoot
    | AskBelow
    (* the directory a name in the path of the root means: whether it gets another name *)
    | AskName
    (* the same of the name itself, when it is that of a symbolic link *)
    | AskLink

fn asked_mask(asked: WatchAsked):<> uint =
    case+ asked of
    | AskRoot() => CHANGES_MASK lor IN_MOVE_SELF
    | AskBelow() => CHANGES_MASK lor IN_DONT_FOLLOW
    | AskName() => IN_MOVE_SELF lor IN_ONLYDIR
    | AskLink() => IN_MOVE_SELF lor IN_DONT_FOLLOW

(* The four words of a record before its name (struct inotify_event, a layout the kernel keeps). *)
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

(* A descriptor whose reads do not wait. *)
fn inotify_open():<!wrt> FdRead =
    count_or_none(int_word(os_inotify_init(g0uint2int_uint_int(IN_NONBLOCK lor IN_CLOEXEC))))

(* The watch of what is at path, or ~1 (errno_now). What is watched already keeps its number: the answer
   tells whether the path still names it. *)
fn inotify_watch(fd: Fd, path: string, asked: WatchAsked):<!wrt> [r:int | r >= ~1] int(r) =
    count_or_none(int_word(os_inotify_add_watch(fd, path, asked_mask(asked))))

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
macdef NO_ENTRY = @{wd = 0, offset = 0, length = 0}
(* The bytes of the paths are cleared out when they are twice those in use, and not below this length. *)
macdef PATHS_FLOOR = 4096
(* No length of the paths reaches here: an entry of it has no path. *)
macdef NO_PATH = SZ_MAX_VALUE

fun table_make(slots: natLte(WATCH_LIMIT)): WatchTable(0) =
    WatchTableOf(
        mem_array_make_elt<WatchEntry>(i2sz(slots), NO_ENTRY),
        slots,
        0,
        buf_make(256),
        PATHS_FLOOR
    )

fun table_free{c:nat}(t: WatchTable(c)): void = let
    val+ ~WatchTableOf(entries, slots, _, paths, _) = t
    val () = buf_free(paths)
in
    mem_array_free<WatchEntry>(entries, i2sz(slots))
end

fun table_count{c:nat}(t: !WatchTable(c)): [c <= WATCH_LIMIT] int(c) = let
    val+ WatchTableOf(_, _, count, _, _) = t
in
    count
end

fun table_entry{c,i:nat | i < c}(t: !WatchTable(c), i: int(i)): WatchEntry = let
    val+ WatchTableOf(entries, _, _, _, _) = t
in
    arrayptr_get_at_gint<WatchEntry>(entries, i)
end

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

(* The path of entry i. Bytes outside what paths holds (the type does not tie the two together) name no
   path. *)
fun table_path{c,i:nat | i < c}(t: !WatchTable(c), i: int(i)): Option_vt(Buf) = let
    val e = table_entry(t, i)
    val+ WatchTableOf(_, _, _, paths, _) = t
    val () = buf_index_borrow(paths)
    val r = span_path(paths, bufn_len(paths), e.offset, e.length)
    val () = buf_unindex_borrow(paths)
in
    r
end

(* Whether the path of entry i is dir or lies below it. *)
fun table_is_in{c,i:nat | i < c}(t: !WatchTable(c), i: int(i), dir: !Buf): bool = let
    val e = table_entry(t, i)
    val size = buf_len(dir)
    val+ WatchTableOf(_, _, _, paths, _) = t
in
    if e.length = size then
        buf_range_eq(paths, e.offset, dir, 0, size)
    else if buf_byte_is(paths, e.offset + size, 47) then
        e.length > size andalso buf_range_eq(paths, e.offset, dir, 0, size)
    else
        false
end

(* A path's length, or one more than any has. *)
typedef PathLength = [n:nat | n <= SZ_MAX + 1] int(n)

(* The last of the first i entries whose path has at least that many bytes, or ~1. Most entries are passed over
   here, without a look at their paths. *)
fun find_long{c,i:nat | i <= c} .<i>. (
    t: !WatchTable(c),
    i: int(i),
    least: PathLength
): [r:int | ~1 <= r; r < i] int(r) =
    if i = 0 then
        ~1
    else let
        val e = table_entry(t, i - 1)
    in
        if e.length >= least then
            i - 1
        else
            find_long(t, i - 1, least)
    end

(* The slots after a full table of m: twice as many, up to WATCH_LIMIT. *)
fun more_slots{m:nat | m < WATCH_LIMIT}(m: int(m)): [k:int | m < k; k <= WATCH_LIMIT] int(k) =
    if m < FIRST_SLOTS then
        FIRST_SLOTS
    else if 2 * m <= WATCH_LIMIT then
        2 * m
    else
        WATCH_LIMIT

(* The path of e, one of the held bytes of paths, behind those of fresh. *)
fun entry_moved{m:nat | m <= SZ_MAX}{h:nat | h <= m}(
    e: WatchEntry,
    paths: !BufN(m),
    held: int(h),
    fresh: &Buf >> _
): WatchEntry = let
    val off = e.offset
    val len = e.length
in
    if off + len <= held then let
        val at = buf_len(fresh)
        val () = buf_append_range(fresh, paths, off, len)
    in
        @{wd = e.wd, offset = at, length = len}
    end else
        @{wd = e.wd, offset = NO_PATH, length = 1}
end

(* The paths of the c entries from i on, behind those of fresh. *)
fun entries_moved
    {l:addr}
    {k,c,i:nat | i <= c; c <= k; k <= WATCH_LIMIT}
    {m:nat | m <= SZ_MAX}
    {h:nat | h <= m}
    .<c-i>.
(
    entries: !arrayptr(WatchEntry, l, k),
    count: int(c),
    i: int(i),
    paths: !BufN(m),
    held: int(h),
    fresh: &Buf >> _
): void =
    if i < count then let
        val e = entry_moved(arrayptr_get_at_gint<WatchEntry>(entries, i), paths, held, fresh)
        val () = arrayptr_set_at_gint<WatchEntry>(entries, i, e)
    in
        entries_moved(entries, count, i + 1, paths, held, fresh)
    end

(* The paths of the entries alone, in the order of the entries. *)
fun paths_in_use{l:addr}{k,c:nat | c <= k; k <= WATCH_LIMIT}(
    entries: !arrayptr(WatchEntry, l, k),
    count: int(c),
    paths: !Buf
): Buf = let
    var fresh: Buf = buf_make(256)
    val () = buf_index_borrow(paths)
    val held = bufn_len(paths)
    val () = entries_moved(entries, count, 0, paths, held, fresh)
    val () = buf_unindex_borrow(paths)
in
    fresh
end

(* The length from which paths of used bytes are cleared out again. *)
fun paths_room(used: Sz): Sz =
    if used <= 268435456 then
        2 * used + PATHS_FLOOR
    else
        SZ_MAX_VALUE

(* Whether too many bytes of the paths belong to no entry. *)
fun table_is_worn{c:nat}(t: !WatchTable(c)): bool = let
    val+ WatchTableOf(_, _, _, paths, room) = t
in
    buf_len(paths) >= room
end

(* The table with room for one path more: the bytes that no entry has are let go of when they have become too
   many. *)
fun table_cleared_out{c:nat}(t: WatchTable(c)): WatchTable(c) =
    if table_is_worn(t) then let
        val+ ~WatchTableOf(entries, slots, count, paths, _) = t
        val fresh = paths_in_use(entries, count, paths)
        val () = buf_free(paths)
        val room = paths_room(buf_len(fresh))
    in
        WatchTableOf(entries, slots, count, fresh, room)
    end else
        t

(* The entry of the watch wd of dir, whose path is put behind the others. *)
fun entry_made(paths: &Buf >> _, wd: WatchId, dir: !Buf): WatchEntry = let
    val e: WatchEntry = @{wd = wd, offset = buf_len(paths), length = buf_len(dir)}
    val () = append_whole(paths, dir)
in
    e
end

(* The table with dir as the path of entry i. *)
fun table_renamed{c,i:nat | i < c}(t: WatchTable(c), i: int(i), dir: !Buf): WatchTable(c) = let
    val wd = (table_entry(t, i)).wd
    val t = table_cleared_out(t)
    val+ @WatchTableOf(entries, _, _, paths, _) = t
    val () = arrayptr_set_at_gint<WatchEntry>(entries, i, entry_made(paths, wd, dir))
    prval () = fold@(t)
in
    t
end

(* The table with the watch wd of dir behind its c entries. *)
fun table_push{c:nat | c < WATCH_LIMIT}(
    t: WatchTable(c),
    wd: WatchId,
    dir: !Buf
): WatchTable(c + 1) = let
    val+ ~WatchTableOf(entries, slots, count, held, room) = table_cleared_out(t)
    var longer: Buf = held
    val e = entry_made(longer, wd, dir)
    val paths = longer
in
    if count < slots then let
        val () = arrayptr_set_at_gint<WatchEntry>(entries, count, e)
    in
        WatchTableOf(entries, slots, count + 1, paths, room)
    end else let
        val more = more_slots(slots)
        val grown = mem_array_grow<WatchEntry>(entries, i2sz(slots), i2sz(more), NO_ENTRY)
        val () = arrayptr_set_at_gint<WatchEntry>(grown, count, e)
    in
        WatchTableOf(grown, more, count + 1, paths, room)
    end
end

(* The table without entry i: the last one takes its place. *)
fun table_drop{c,i:nat | i < c}(t: WatchTable(c), i: int(i)): WatchTable(c - 1) = let
    val+ ~WatchTableOf(entries, slots, count, paths, room) = t
    val last = arrayptr_get_at_gint<WatchEntry>(entries, count - 1)
    val () = arrayptr_set_at_gint<WatchEntry>(entries, i, last)
in
    WatchTableOf(entries, slots, count - 1, paths, room)
end

(* The table without its entries; the slots stay. *)
fun table_clear{c:nat}(t: WatchTable(c)): WatchTable(0) = let
    val+ ~WatchTableOf(entries, slots, _, paths, _) = t
    val () = buf_clear(paths)
in
    WatchTableOf(entries, slots, 0, paths, PATHS_FLOOR)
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

(* The entry of wd (a new one when the table has none) records dir as its path. *)
fun table_note{c:nat | c < WATCH_LIMIT}(
    table: WatchTable(c),
    wd: WatchId,
    dir: !Buf
): [d:nat | c <= d; d <= WATCH_LIMIT] WatchTable(d) = let
    val found = entry_of(table, wd)
in
    if found >= 0 then
        table_renamed(table, found, dir)
    else
        table_push(table, wd, dir)
end

(* ---- What is covered ------------------------------------------------------------------ *)

(* What a watcher that covered cover still covers once something escaped it. *)
fun cover_missed(cover: WatchCover): WatchCover =
    case+ cover of
    | WatchAll() => WatchMissedSome()
    | WatchMissedSome() => WatchMissedSome()
    | WatchTableFull() => WatchTableFull()
    | WatchKernelFull() => WatchKernelFull()

(* Something escapes this watcher from now on. *)
fun watch_missed(w: !Watcher >> _): void = let
    val+ @WatcherOf(_, _, _, _, missed) = w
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
    val+ @WatcherOf(_, _, _, _, missed) = w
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
    val+ @WatcherOf(_, _, _, _, missed) = w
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

(* ---- A watch more, a watch less ----------------------------------------------------------- *)

(* Whether the kernel watches a directory and the table knows it: it does not when there is none at the
   path, when the kernel refused the watch, or when the table has no room. *)
datatype WatchAdded =
    | WatchTaken
    | WatchNotThere
    | WatchNotTaken
    | WatchNoRoom

(* Why the call that asked for a watch failed. *)
fn not_added{e:int}(errno: int(e)):<> WatchAdded =
    if errno = ENOENT then
        WatchNotThere()
    else if errno = ENOTDIR then
        WatchNotThere()
    else
        WatchNotTaken()

fn is_gone(added: WatchAdded):<> bool =
    case+ added of
    | WatchNotThere() => true
    | WatchTaken() => false
    | WatchNotTaken() => false
    | WatchNoRoom() => false

(* The watch wd of dir in a table that may be full; one the table cannot take is given back. *)
fun note_watch{c:nat | c <= WATCH_LIMIT}(
    fd: Fd,
    table: WatchTable(c),
    wd: WatchId,
    dir: !Buf
): @(WatchedDirs, WatchAdded) =
    if table_count(table) < WATCH_LIMIT then
        @(table_note(table, wd, dir), WatchTaken())
    else let
        val found = entry_of(table, wd)
    in
        if found >= 0 then
            @(table_renamed(table, found, dir), WatchTaken())
        else let
            (* no action: the watch was made just now, and one that is gone already is what is asked for *)
            val () = effect_free(inotify_unwatch(fd, wd))
        in
            @(table, WatchNoRoom())
        end
    end

(* The watch of dir, noted in the table. *)
fun add_watch{c:nat | c <= WATCH_LIMIT}(
    fd: Fd,
    table: WatchTable(c),
    dir: !Buf,
    asked: WatchAsked
): @(WatchedDirs, WatchAdded) = let
    val wd = inotify_watch(fd, buf_cstr(dir), asked)
in
    if wd >= 0 then
        note_watch(fd, table, wd, dir)
    else let
        val why = not_added(int_word(errno_now))
    in
        @(table, why)
    end
end

(* The table without entry i, whose watch is given back. *)
fun drop_entry{c,i:nat | i < c}(fd: Fd, table: WatchTable(c), i: int(i)): WatchTable(c - 1) = let
    val e = table_entry(table, i)
    (* no action: a watch the kernel already dropped (its directory is gone) cannot be removed *)
    val () = effect_free(inotify_unwatch(fd, e.wd))
in
    table_drop(table, i)
end

(* ---- Whether the paths still name the directories --------------------------------------------- *)

(* This directory (a terminated path) is not watched. *)
fun tell_failed(dir: !Buf): void = println!("event=watch status=failed path=", buf_cstr(dir))

(* Entry i with its path: it stays only if the path still names its directory. Another one there takes its
   place: that it came is told by a record of its own, which has it walked. *)
fun check_path{c,i:nat | i < c; c <= WATCH_LIMIT}(
    fd: Fd,
    table: WatchTable(c),
    i: int(i),
    path: !Buf,
    missed: &WatchCover >> _
): [d:nat | i <= d; d <= WATCH_LIMIT] WatchTable(d) = let
    val e = table_entry(table, i)
    val now = inotify_watch(fd, buf_cstr(path), AskBelow())
in
    if now = e.wd then
        table
    else if now >= 0 then
        table_note(drop_entry(fd, table, i), now, path)
    else let
        val why = not_added(int_word(errno_now))
        val () =
            if is_gone(why) then
                ()
            else let
                (* it may still be there: nothing tells of its changes now *)
                val () = missed := cover_missed(missed)
            in
                tell_failed(path)
            end
    in
        drop_entry(fd, table, i)
    end
end

(* What is known of the paths below a directory. *)
datatype PathsAre =
    (* they lead through a directory that is there: each is asked *)
    | PathsDoubted
    (* they lead through nothing, or through a link: whatever they name is not in the tree *)
    | PathsDead

(* Those of the first i entries whose path is dir or lies below it, and has at least that many bytes. From the
   last one down: what takes the place of a dropped one was looked at. *)
fun check_entries{c,i:nat | i <= c; c <= WATCH_LIMIT} .<i>. (
    fd: Fd,
    table: WatchTable(c),
    i: int(i),
    dir: !Buf,
    least: PathLength,
    paths: PathsAre,
    missed: &WatchCover >> _
): WatchedDirs = let
    val at = find_long(table, i, least)
in
    if at < 0 then
        table
    else if table_is_in(table, at, dir) then (
        case+ paths of
        | PathsDead() => check_entries(fd, drop_entry(fd, table, at), at, dir, least, paths, missed)
        | PathsDoubted() =>
            case+ table_path(table, at) of
            | ~None_vt() => check_entries(fd, table, at, dir, least, paths, missed)
            | ~Some_vt(path) => let
                    val checked = check_path(fd, table, at, path, missed)
                    val () = buf_free(path)
                in
                    check_entries(fd, checked, at, dir, least, paths, missed)
                end
    ) else
        check_entries(fd, table, at, dir, least, paths, missed)
end

(* A directory came to dir. One that was there before it is told of by its own records; but what was watched
   below dir may have been found in the one that came, and have left it before that was watched. *)
fun check_below(w: !Watcher >> _, fd: Fd, dir: !Buf): void = let
    val+ @WatcherOf(_, table, _, _, missed) = w
    val count = table_count(table)
    val least = buf_len(dir) + 1
    val () = table := check_entries(fd, table, count, dir, least, PathsDoubted(), missed)
    prval () = fold@(w)
in
end

(* A directory left the path dir. The record of where it went follows, if it stays in the tree: until that
   is read its watches are kept, as they are the same there. *)
fun note_left(w: !Watcher >> _, dir: !Buf): void = let
    val+ @WatcherOf(_, _, _, left, _) = w
    val () = buf_clear(left)
    val () = append_whole(left, dir)
    val () = buf_terminate(left)
    prval () = fold@(w)
in
end

(* What left the path noted last is watched there no more. Another directory may be there by now: its watch is
   noted as any that is made. *)
fun check_left(w: !Watcher >> _, fd: Fd): void = let
    val+ @WatcherOf(_, table, _, left, missed) = w
in
    if buf_len(left) > 0 then let
        val @(noted, there) = add_watch(fd, table, left, AskBelow())
        val paths = (
            if is_gone(there) then
                PathsDead()
            else
                PathsDoubted()
        ): PathsAre
        val count = table_count(noted)
        val least = buf_len(left)
        val () = table := check_entries(fd, noted, count, left, least, paths, missed)
        val () = buf_clear(left)
        prval () = fold@(w)
    in
    end else let
        prval () = fold@(w)
    in
    end
end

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

(* The same, and the watcher does not tell of everything then. *)
fun watch_failed(w: !Watcher >> _, dir: !Buf): void = let
    val () = watch_missed(w)
in
    tell_failed(dir)
end

(* The kernel refused to watch dir, which is there. A watch needs the right to read the directory, as
   opening it does: one that opens lacks a free watch, as the directories after it do. One that does not
   open is left out alone, with what is below it; one that is gone by now is nothing to watch. *)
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
    | ~DirIsAbsent() => WatchPast()
    | ~DirNotOpened(e) => let
            val () = watch_failed(w, dir)
            val () = watch_cut(w, e)
        in
            WatchPast()
        end
end

(* Watches the directory dir (a terminated path); a wd already known gets its new path. The first one is the
   root. A directory that is gone when it comes to be watched hides nothing: the record that it left its
   path, or came to another, is read later. *)
fun watch_one(w: !Watcher >> _, fd: Fd, dir: !Buf): WatchNext = let
    val+ @WatcherOf(_, table, _, _, _) = w
    val asked = (
        if table_count(table) = 0 then
            AskRoot()
        else
            AskBelow()
    ): WatchAsked
    val @(noted, added) = add_watch(fd, table, dir, asked)
    val () = table := noted
    prval () = fold@(w)
in
    case+ added of
    | WatchTaken() => WatchOn()
    | WatchNotThere() => WatchPast()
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

(* ---- The path of the root --------------------------------------------------------------------- *)

(* Asks for the changes of the name dir, one the path of the root goes through. *)
fun ask_name(w: !Watcher >> _, fd: Fd, dir: !Buf, asked: WatchAsked): WatchAdded = let
    val+ @WatcherOf(_, _, above, _, _) = w
    val @(noted, added) = add_watch(fd, above, dir, asked)
    val () = above := noted
    prval () = fold@(w)
in
    added
end

(* The kernel refused to watch a name of the path of the root. A directory this user may not list cannot be watched,
   and its name is not this user's to change as a rule: that it changed would not be told, which is logged, and
   everything below the root still is. Without a free watch there is none for the tree either. *)
fun name_refused(w: !Watcher >> _, dir: !Buf): WatchNext = let
    var handle: ptr?
in
    case+ open_dir(buf_cstr(dir), handle) of
    | ~DirIsOpen() => let
            val () = dir_close(handle)
            val () = watch_kernel_full(w)
        in
            WatchStop()
        end
    | ~DirIsAbsent() => WatchPast()
    | ~DirNotOpened(e) => let
            val () = println!(
                "event=watch status=name_unwatched reason=",
                ingress_error_name(e),
                " path=",
                buf_cstr(dir)
            )
        in
            WatchPast()
        end
end

(* The name dir itself, which may be that of a link. *)
fun watch_link(w: !Watcher >> _, fd: Fd, dir: !Buf): WatchNext =
    case+ ask_name(w, fd, dir, AskLink()) of
    | WatchTaken() => WatchOn()
    | WatchNotThere() => WatchOn()
    | WatchNotTaken() => name_refused(w, dir)
    | WatchNoRoom() => let
            val () = watch_full(w)
        in
            WatchStop()
        end

(* A directory above the root, and the link to it when the path has one there. *)
fun watch_name(w: !Watcher >> _, fd: Fd, dir: !Buf): WatchNext =
    case+ ask_name(w, fd, dir, AskName()) of
    | WatchTaken() => watch_link(w, fd, dir)
    (* the root is not there either, which its own watch tells *)
    | WatchNotThere() => WatchPast()
    | WatchNotTaken() => name_refused(w, dir)
    | WatchNoRoom() => let
            val () = watch_full(w)
        in
            WatchStop()
        end

(* The first len bytes of path, terminated. *)
fun path_up_to(path: !Buf, len: Sz): Buf = let
    val () = buf_index_borrow(path)
    val [h:int] held = bufn_len(path)
    val keep = (if len <= held then len else held): [k:nat | k <= h] int(k)
    var part: Buf = buf_make(keep + 1)
    val () = buf_append_range(part, path, 0, keep)
    val () = buf_terminate(part)
    val () = buf_unindex_borrow(path)
in
    part
end

(* Every directory the path root names on its way, from the byte at i on, and the name of the root itself. What
   comes next: the walk of the tree, or nothing when the root cannot be watched or no watch is left. *)
fun watch_names{n:nat | n <= SZ_MAX}{i:nat | i <= n} .<n-i>. (
    w: !Watcher >> _,
    fd: Fd,
    root: !Buf,
    size: int(n),
    i: int(i)
): WatchNext = let
    val slash = buf_find_byte(root, i, size, 47)
in
    if slash < 0 then
        watch_link(w, fd, root)
    else if slash = 0 then
        (* the top directory has no name *)
        watch_names(w, fd, root, size, slash + 1)
    else let
        val dir = path_up_to(root, slash)
        val next = watch_name(w, fd, dir)
        val () = buf_free(dir)
    in
        case+ next of
        | WatchOn() => watch_names(w, fd, root, size, slash + 1)
        | WatchPast() => watch_names(w, fd, root, size, slash + 1)
        | WatchStop() => WatchStop()
    end
end

(* ---- A watcher -------------------------------------------------------------------------------- *)

fn watcher_of(fd: FdRead): Watcher =
    WatcherOf(fd, table_make(0), table_make(0), buf_make(1), WatchAll())

implement change_watch_open() = let
    val fd = inotify_open()
    val () =
        if fd < 0 then
            println!("event=watch status=unavailable reason=inotify_init")
        else
            ()
in
    watcher_of(fd)
end

implement change_watch_idle() = watcher_of(~1)

implement change_watch_close(w) = let
    val+ ~WatcherOf(fd, table, above, left, _) = w
    val () =
        if fd >= 0 then
            (* no action: the descriptor is gone either way *)
            seen_int(int_word(os_close(fd)))
        else
            ()
    val () = table_free(table)
    val () = table_free(above)
in
    buf_free(left)
end

(* The descriptor, ~1 for an idle watcher. *)
fun watch_fd(w: !Watcher): FdRead = let
    val+ WatcherOf(fd, _, _, _, _) = w
in
    fd
end

implement change_watch_wake(w) = watch_fd(w)

implement change_watch_complete(w) = let
    val+ WatcherOf(fd, table, _, _, missed) = w
in
    case+ missed of
    | WatchAll() => fd >= 0 andalso table_count(table) > 0
    | WatchMissedSome() => false
    | WatchTableFull() => false
    | WatchKernelFull() => false
end

(* The watches are removed one by one: the descriptor stays, as the event loop sleeps on
   it (it waits no more for one that was closed). *)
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
        (* a watch the kernel already dropped (its directory is gone) cannot be removed *)
        val () = effect_free(inotify_unwatch(fd, e.wd))
    in
        drop_watches(count, fd, table, i + 1)
    end

(* The most reads that empty the queue of a descriptor nothing is watched through: many times what the kernel
   holds (fs.inotify.max_queued_events). What is left after them is read by the polls. *)
macdef DISCARD_READS = 4096

fun discard_records{k:nat}{c:nat | c >= 16384} .<k>. (left: int(k), fd: Fd, b: !BufN(c)): void =
    if left > 0 then (
        if inotify_read(fd, b, READ_BYTES) > 0 then
            discard_records(left - 1, fd, b)
        else
            ()
    ) else
        ()

(* The table of nothing: its watches are given back. *)
fun table_given_back{c:nat | c <= WATCH_LIMIT}(fd: Fd, table: WatchTable(c)): WatchTable(0) = let
    val () = drop_watches(table_count(table), fd, table, 0)
in
    table_clear(table)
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

(* Nothing is watched, and no record waits. The kernel tells of every watch that goes: more of them than it
   holds would count as changes of the next tree that were dropped. *)
fun watch_nothing(w: !Watcher >> _, fd: Fd): void = let
    val+ @WatcherOf(_, table, above, left, missed) = w
    val () = table := table_given_back(fd, table)
    val () = above := table_given_back(fd, above)
    val () = buf_clear(left)
    val () = missed := WatchAll()
    prval () = fold@(w)
    val room = bufn_make(READ_BYTES)
    val () = discard_records(DISCARD_READS, fd, room)
in
    bufn_free(room)
end

(* The walk from root watched nothing, and nothing else was told of it: there is no directory. *)
fun tell_no_root(w: !Watcher >> _, root: !Buf): void = let
    val+ WatcherOf(_, table, _, _, missed) = w
    val watched = table_count(table)
in
    case+ missed of
    | WatchAll() => if watched = 0 then watch_failed(w, root) else ()
    | WatchMissedSome() => ()
    | WatchTableFull() => ()
    | WatchKernelFull() => ()
end

(* The names before the tree: a change of one of them while the tree is walked is told then. *)
fun watch_instead(w: !Watcher >> _, fd: Fd, root: !Buf): void = let
    val () = watch_nothing(w, fd)
    val clean = without_slash(root)
    val () = buf_terminate(clean)
    val () =
        if buf_len(clean) > 0 then let
            val () =
                case+ watch_names(w, fd, clean, buf_len(clean), 0) of
                | WatchOn() => watch_below(w, fd, clean)
                | WatchPast() => ()
                | WatchStop() => ()
        in
            tell_no_root(w, clean)
        end else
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

(* The directory of wd as a new terminated path, or None for a wd of no directory of the tree. *)
fun dir_of_watch(w: !Watcher, wd: WatchId): Option_vt(Buf) = let
    val+ WatcherOf(_, table, _, _, _) = w
    val i = entry_of(table, wd)
in
    if i >= 0 then table_path(table, i) else None_vt()
end

(* Whether wd is that of a name above the root, or of the link the root is. *)
fun is_above(w: !Watcher, wd: WatchId): bool = let
    val+ WatcherOf(_, _, above, _, _) = w
in
    entry_of(above, wd) >= 0
end

(* What only the root and the names above it are asked for: the path of the root may name another directory now,
   or none. A watch that was given back is no longer known. *)
fun name_changed(w: !Watcher >> _, wd: WatchId): void = let
    val+ WatcherOf(_, table, _, _, _) = w
    val i = entry_of(table, wd)
in
    if i >= 0 then
        watch_missed(w)
    else if is_above(w, wd) then
        watch_missed(w)
    else
        ()
end

(* The kernel removed the watch: its entry goes. The first entry is the root of the tree: without it nothing
   more would be told. A watch this watcher gave back itself is told of too, and has no entry. *)
fun forget_watch(w: !Watcher >> _, wd: WatchId): void = let
    val+ @WatcherOf(_, table, _, _, missed) = w
    val i = entry_of(table, wd)
in
    if i >= 0 then let
        val () =
            if i = 0 then
                missed := cover_missed(missed)
            else
                ()
        val () = table := table_drop(table, i)
        prval () = fold@(w)
    in
    end else let
        prval () = fold@(w)
    in
        if is_above(w, wd) then watch_missed(w) else ()
    end
end

(* What happened, as the bits of a record's mask (word_at). *)
typedef EventMask = [m:nat | m < 2147483648] int(m)

fun has_bit(mask: EventMask, bit: uint): bool = (u_of(mask) land bit) <> u_zero()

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

(* A directory has a new name in the one the record is of. *)
fun is_arrival(mask: EventMask): bool =
    has_bit(mask, IN_ISDIR) andalso (has_bit(mask, IN_CREATE) orelse has_bit(mask, IN_MOVED_TO))

(* A directory lost its name there and is still somewhere. *)
fun is_departure(mask: EventMask): bool =
    has_bit(mask, IN_ISDIR) andalso has_bit(mask, IN_MOVED_FROM)

(* What the record says of the watched directories: path is a name of the tree. *)
fun follow_change(w: !Watcher >> _, fd: Fd, mask: EventMask, path: !Buf): void =
    if is_arrival(mask) then let
        val () = check_below(w, fd, path)
    in
        watch_below(w, fd, path)
    end else if is_departure(mask) then
        note_left(w, path)
    else
        ()

(* The directory dir of a record whose name is the n bytes at s: the changed path, or None for a record that
   names none of the user's. *)
fun named_path{m:nat | m <= SZ_MAX}{s,n:nat | s + n <= m}(
    w: !Watcher >> _,
    fd: Fd,
    mask: EventMask,
    dir: !Buf,
    b: !BufN(m),
    s: int(s),
    n: int(n)
): Option_vt(Buf) =
    if n < 1 then
        None_vt()
    else if bufn_get(b, s) = 46 then
        None_vt()
    else let
        val path = child_of(dir, b, s, n)
        val () = follow_change(w, fd, mask, path)
    in
        Some_vt(path)
    end

(* One record: u bytes of it lie in the read, from s. *)
fun record_named{m:nat | m <= SZ_MAX}{s,u:nat | s + u <= m}(
    w: !Watcher >> _,
    fd: Fd,
    wd: WatchId,
    mask: EventMask,
    b: !BufN(m),
    s: int(s),
    u: int(u)
): Option_vt(Buf) =
    if has_bit(mask, IN_IGNORED) then let
        val () = forget_watch(w, wd)
    in
        None_vt()
    end else if has_bit(mask, IN_MOVE_SELF) then let
        val () = name_changed(w, wd)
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

(* The same after a directory left its path. The next record may say where to: the walk from there gives its
   watches their new paths, and those that then still have an old one are out of the tree. Any other record
   is read without them. *)
fun record_path{m:nat | m <= SZ_MAX}{s,u:nat | s + u <= m}(
    w: !Watcher >> _,
    fd: Fd,
    wd: WatchId,
    mask: EventMask,
    b: !BufN(m),
    s: int(s),
    u: int(u)
): Option_vt(Buf) =
    if is_arrival(mask) then let
        val p = record_named(w, fd, wd, mask, b, s, u)
        val () = check_left(w, fd)
    in
        p
    end else let
        val () = check_left(w, fd)
    in
        record_named(w, fd, wd, mask, b, s, u)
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
            if has_bit(mask, IN_Q_OVERFLOW) then let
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
        val () = check_left(w, fd)
    in
        WatchReadOf(xs, n, lost)
    end
end
