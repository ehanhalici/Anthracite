(* os/change_watch.sats over ReadDirectoryChangesW: one open directory tells of the whole tree below it. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "os/change_watch.sats"
staload "os/changes.sats"
staload "os/files.sats"
staload "os/wake.sats"
staload "os_win/handle.sats"
staload "os_win/watch_state.sats"
staload "os_win/change_records.sats"
staload "os_win/change_watch_c.sats"
staload "os_win/files_io.sats"
#include "foundation/checked_ix.hats"

(* ---- Reads --------------------------------------------------------------------------------- *)

fn kinds_asked():<> uint =
    g0uint_lor(
        FILE_NOTIFY_CHANGE_FILE_NAME,
        g0uint_lor(FILE_NOTIFY_CHANGE_DIR_NAME, FILE_NOTIFY_CHANGE_LAST_WRITE)
    )

(* What is left of a watched directory when its read cannot go on. *)
fn read_given_up{h:addr}{l:agz}(
    held: Held(h), room: ReadRoom(l) | directory: ptr(h),
    at: ptr(l)
):<!wrt> void = let
    val () = handle_close(held | directory)
    (* memory that is not given back goes with the process *)
    val _ = os_read_room_free(room | at)
in
end

(* Waits for the next changes, which set the event; true when it does. *)
datavtype ReadBegun(h:addr,l:addr) =
    | ReadBegun(h, l) of (ReadGoing(h, l) | (*none*) )
    | ReadRefused(h, l) of ()

fn read_begun{h:addr}{l:agz}(
    held: Held(h), room: ReadRoom(l) | directory: ptr(h),
    at: ptr(l),
    event: ptr
):<!wrt> ReadBegun(h, l) = let
    prval (words, records) = room
    val () = at->Internal := 0ULL
    val () = at->InternalHigh := 0ULL
    val () = at->Offset := 0u
    val () = at->OffsetHigh := 0u
    val () = at->hEvent := event
    prval asked = ReadNot(held, (words, records))
    val going = os_read_changes(
        asked | directory,
        ptr_add<byte>(at, READ_WORDS_BYTES),
        i2u(WATCH_BYTES),
        1,
        kinds_asked(),
        the_null_ptr,
        at,
        the_null_ptr
    )
in
    if going != 0 then let
        prval ReadGoes(pf) = asked
    in
        ReadBegun(pf | )
    end else let
        prval ReadNot(held, room) = asked
        val () = read_given_up(held, room | directory, at)
    in
        ReadRefused()
    end
end

(* The read has ended, whatever it brought: what it wrote is told, and the next one asked for. *)
datavtype ReadAgain(h:addr,l:addr) =
    | ReadOn(h, l) of (ReadGoing(h, l) | (*none*) )
    | ReadOver(h, l) of ()

(* The records are the first bytes of the room. A read that failed or brought nothing says that changes were
   dropped. *)
fn read_told{l:agz}{b:int}(
    room: !ReadRoom(l) | at: ptr(l),
    bytes: int(b),
    telling: &Telling >> _
):<1> void = let
    prval (words, records) = room
    val p = ptr_add<byte>(at, READ_WORDS_BYTES)
    val () =
        if bytes <= 0 then
            telling.whole := TellsSome()
        else if bytes <= WATCH_BYTES then
            records_told(!p, bytes, telling)
        else
            telling.whole := TellsSome()
    prval () = room := (words, records)
in
end

fn read_next{h:addr}{l:agz}(
    going: ReadGoing(h, l) | directory: ptr(h),
    at: ptr(l),
    event: ptr,
    telling: &Telling >> _
):<1> ReadAgain(h, l) = let
    var bytes: uint = 0u
    val (held, room | ended) = os_read_ended(going | directory, at, bytes, 1)
    val told = (
        if int_word(ended) <> 0 then
            int_word(g0uint2int_uint_int(bytes))
        else
            0
    ): [b:int] int(b)
    val () = read_told(room | at, told, telling)
in
    case+ read_begun(held, room | directory, at, event) of
    | ~ReadBegun(going | ) => ReadOn(going | )
    | ~ReadRefused() => ReadOver()
end

(* The end of a read that goes on, and of its directory. *)
fn read_stopped{h:addr}{l:agz}(
    going: ReadGoing(h, l) | directory: ptr(h),
    at: ptr(l)
):<!wrt> void = let
    (* a read that has just ended has nothing to cancel; either way the wait below sees its end *)
    val _ = os_read_cancel(going | directory, at)
    var bytes: uint = 0u
    val (held, room | _) = os_read_ended(going | directory, at, bytes, 1)
in
    read_given_up(held, room | directory, at)
end

(* ---- A tree -------------------------------------------------------------------------------------- *)

fn tree_dropped(tree: WatchedTree):<!ntm,!ref,!wrt> void =
    case+ tree of
    | ~TreeNone() => ()
    | ~TreeWatched(going | directory, at, root, _, _) => let
            val () = read_stopped(going | directory, at)
        in
            buf_free(root)
        end

(* root (a terminated path) is not watched. *)
fn watch_failed(root: !Buf): void = println!("event=watch status=failed path=", buf_cstr(root))

(* The open directory with its first read. *)
fn tree_begun{h:addr}(
    held: Held(h) | directory: ptr(h),
    event: ptr,
    root: Buf,
    name: RootName
): WatchedTree = let
    val (given | at) = os_read_room_new(LPTR, i2sz(READ_WORDS_BYTES + WATCH_BYTES))
in
    if at > the_null_ptr then let
        prval Some_v(room) = given
    in
        case+ read_begun(held, room | directory, at, event) of
        | ~ReadBegun(going | ) => TreeWatched(going | directory, at, root, name, WatchAll())
        | ~ReadRefused() => let
                val () = watch_failed(root)
                val () = buf_free(root)
            in
                TreeNone()
            end
    end else let
        prval None_v() = given
        val () = handle_close(held | directory)
        val () = watch_failed(root)
        val () = buf_free(root)
    in
        TreeNone()
    end
end

(* The directory is opened so that others may do everything with it meanwhile, rename and remove it too. *)
fn root_way():<> OpenAs =
    @{
        access = g0uint_lor(FILE_LIST_DIRECTORY, FILE_READ_ATTRIBUTES),
        share = share_all(),
        how = OPEN_EXISTING,
        flags = g0uint_lor(FILE_FLAG_BACKUP_SEMANTICS, FILE_FLAG_OVERLAPPED)
    }

fn tree_opened(event: ptr, root: Buf): WatchedTree =
    case+ open_path(buf_cstr(root), root_way()) of
    | ~NotOpened(_) => let
            val () = watch_failed(root)
            val () = buf_free(root)
        in
            TreeNone()
        end
    | ~Opened(held | directory) => let
            val found = found_of(held | directory)
        in
            if found.directory then
                tree_begun(
                    held | directory,
                    event,
                    root,
                    @{device = found.device, inode = found.inode}
                )
            else let
                val () = handle_close(held | directory)
                val () = watch_failed(root)
                val () = buf_free(root)
            in
                TreeNone()
            end
        end

(* The path of root without a '/' at its end, so the paths told are those of the program's tree and tabs. A drive alone
   (X:) is its root (os_win/files_path.sats path_spelled). *)
fn without_slash(root: !Buf): Buf = let
    var clean: Buf = buf_clone(root, 0)
    val size = buf_len(clean)
    val () = if size > 1 then if buf_byte_is(clean, size - 1, 47) then buf_truncate(clean, size - 1)
    val () = buf_terminate(clean)
in
    clean
end

(* ---- The watcher ------------------------------------------------------------------------------------ *)

implement change_watch_idle() = WatcherOf(None_v() | the_null_ptr, TreeNone())

implement change_watch_open() = let
    val (given | event) = os_event_new(the_null_ptr, 1, 0, the_null_ptr)
    val () =
        if event > the_null_ptr then
            ()
        else
            println!("event=watch status=unavailable reason=event")
in
    WatcherOf(given | event, TreeNone())
end

fn event_closed{e:agez}(given: option_v(Held(e), e > null) | event: ptr(e)):<!wrt> void =
    if event > the_null_ptr then let
        prval Some_v(held) = given
    in
        handle_close(held | event)
    end else let
        prval None_v() = given
    in
    end

(* The read ends first: the system sets the event with it. *)
implement change_watch_close(w) = let
    val+ ~WatcherOf(given | event, tree) = w
    val () = tree_dropped(tree)
in
    event_closed(given | event)
end

implement change_watch_wake(w) = let
    val+ WatcherOf(_ | event, _) = w
in
    event
end

implement change_watch_complete(w) = let
    val+ WatcherOf(_ | _, tree) = w
in
    case+ tree of
    | TreeNone() => false
    | TreeWatched(_ | _, _, _, _, cover) => (
            case+ cover of
            | WatchAll() => true
            | WatchMissedSome() => false
        )
end

fn tree_for(event: ptr, root: !Buf): WatchedTree =
    if event = the_null_ptr then
        TreeNone()
    else if buf_len(root) = 0 then
        TreeNone()
    else let
        (* the end of the last read set it; no error: the event is the watcher's own *)
        val _ = os_event_reset(event)
    in
        tree_opened(event, without_slash(root))
    end

implement change_watch_tree(w, root) = let
    val+ @WatcherOf(given | event, tree) = w
    val () = tree_dropped(tree)
    val () = tree := tree_for(event, root)
    prval () = fold@(w)
in
end

(* ---- Polls ---------------------------------------------------------------------------------------------- *)

(* The reads of one poll, at most: what comes after them waits for the next. *)
macdef READS_PER_POLL = 64

fn is_set(event: ptr):<!wrt> bool = os_wait_one(event, 0u) = WAIT_OBJECT_0

(* The reads that have ended are told, and each is followed by the next. A directory that cannot be read any more (it
   was removed) is watched no longer. *)
fun reads_told{k:nat} .<k>. (
    event: ptr,
    tree: WatchedTree,
    telling: &Telling >> _,
    left: int(k)
):<1> WatchedTree =
    if left = 0 then
        tree
    else
        case+ tree of
        | ~TreeNone() => TreeNone()
        | ~TreeWatched(going | directory, at, root, name, cover) =>
            if not(is_set(event)) then
                TreeWatched(going | directory, at, root, name, cover)
            else
                case+ read_next(going | directory, at, event, telling) of
                | ~ReadOn(going | ) => reads_told(
                        event,
                        TreeWatched(going | directory, at, root, name, cover),
                        telling,
                        left - 1
                    )
                | ~ReadOver() => let
                        val () = buf_free(root)
                        val () = telling.whole := TellsSome()
                        (* a watcher of nothing has no news; no error: the event is the watcher's own *)
                        val _ = os_event_reset(event)
                    in
                        TreeNone()
                    end

(* Whether the path of the root still names the directory that is watched. *)
fn is_root_there(root: !Buf, name: RootName):<1> bool = let
    val found = found_at(buf_cstr(root), LinkFollowed())
in
    if found.exists then
        found.device = name.device andalso found.inode = name.inode
    else
        false
end

(* The tree after a poll: something escaped the watcher when not all was told, or when what happens at the path of the
   root happens in another directory. That stays so until a tree is watched anew. *)
fn tree_judged(tree: WatchedTree, told: TellWhole):<1> WatchedTree =
    case+ tree of
    | ~TreeNone() => TreeNone()
    | ~TreeWatched(going | directory, at, root, name, cover) => let
            val there = (
                case+ told of
                | TellsAll() => is_root_there(root, name)
                | TellsSome() => false
            ): bool
        in
            TreeWatched(
                going | directory,
                at,
                root,
                name,
                if there then cover else WatchMissedSome()
            )
        end

fn is_whole(whole: TellWhole):<> bool =
    case+ whole of
    | TellsAll() => true
    | TellsSome() => false

(* The path of a change as the program writes it. *)
fn full_path(root: !Buf, below: !Buf):<1> Buf = let
    var path: Buf = buf_clone(root, buf_len(below) + 2)
    val () =
        if buf_len(below) > 0 then let
            val () = buf_push(path, 47)
        in
            buf_push_cstr(path, buf_cstr(below))
        end
    val () = buf_terminate(path)
in
    path
end

(* A write into a directory says that an entry of it came or went, which is told by itself; and what is gone by now is
   told by its going. *)
fn is_change(path: !Buf, kind: ChangeKind):<1> bool =
    case+ kind of
    | ChangeCame() => true
    | ChangeWent() => true
    | ChangeNamedAway() => true
    | ChangeNamedHere() => true
    | ChangeWritten() => let
            val found = found_at(buf_cstr(path), LinkFollowed())
        in
            if found.exists then
                not(found.directory)
            else
                false
        end

(* What is told, the first change first. *)
fun changes_of{n,m:nat | n + m <= CHANGES_MAX} .<n>. (
    root: !Buf,
    told: Told(n),
    changes: Changes(m),
    count: int(m),
    lost: bool
):<1> WatchRead =
    case+ told of
    | ~ToldNil() => WatchReadOf(changes, count, lost)
    | ~ToldCons(below, kind, rest) => let
            val path = full_path(root, below)
            val () = buf_free(below)
        in
            if is_change(path, kind) then
                changes_of(root, rest, ChangesCons(path, changes), count + 1, lost)
            else let
                val () = buf_free(path)
            in
                changes_of(root, rest, changes, count, lost)
            end
        end

implement change_watch_poll(w) = let
    val+ @WatcherOf(given | event, tree) = w
in
    case+ tree of
    | TreeNone() => let
            prval () = fold@(w)
        in
            WatchReadOf(ChangesNil(), 0, false)
        end
    | TreeWatched(_ | _, _, watched, _, _) => let
            val root = buf_clone(watched, 0)
            val () = buf_terminate(root)
            var telling: Telling = @{changes = ToldNil(), count = 0, whole = TellsAll()}
            val () = tree := reads_told(event, tree, telling, READS_PER_POLL)
            val+ @{changes = told, count = _, whole = said} = telling
            val () = tree := tree_judged(tree, said)
            prval () = fold@(w)
            val read = changes_of(root, told, ChangesNil(), 0, not(is_whole(said)))
            val () = buf_free(root)
        in
            read
        end
end
