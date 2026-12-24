(* os/files.sats over the tree in memory. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "data_text/source/text_source.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os_memory/memory_tree.sats"
staload "os_memory/memory_act.sats"
staload "os_memory/memory_os.sats"

(* ---- What is there ------------------------------------------------------------- *)

fn node_at(path: string, last: LastLink):<1> NodeId = let
    val (lent | tree) = tree_lent()
    prval (at, give_back) = lent
    val id = tree_at(!tree, path, last)
    prval () = give_back(at)
in
    id
end

fn node_is(id: NodeId):<1> NodeIs = let
    val (lent | tree) = tree_lent()
    prval (at, give_back) = lent
    val is = tree_is(!tree, id)
    prval () = give_back(at)
in
    is
end

fn node_times(id: NodeId):<1> Option_vt(NodeTimes) = let
    val (lent | tree) = tree_lent()
    prval (at, give_back) = lent
    val times = tree_times(!tree, id)
    prval () = give_back(at)
in
    times
end

fn node_bytes(id: NodeId):<1> Option_vt(Buf) = let
    val (lent | tree) = tree_lent()
    prval (at, give_back) = lent
    val bytes = tree_bytes(!tree, id)
    prval () = give_back(at)
in
    bytes
end

(* Whether a call that only answers yes or no is answered: one that fails says no. *)
fn is_answered(call: MemoryCall):<1> bool =
    case+ call_begins(call) of
    | CallGoes() => true
    | CallFails() => false
    | CallNotAllowed() => false

(* The answer r of such a call. *)
fn answer(r: bool):<1> bool = let
    val () = call_ends()
in
    r
end

(* The bytes of the file at path; none for a directory and for nothing. *)
fn file_bytes(path: string):<1> Option_vt(Buf) = let
    val id = node_at(path, LinkFollowed())
in
    case+ node_is(id) of
    | IsFile() => node_bytes(id)
    | IsDir() => None_vt()
    | IsLink() => None_vt()
    | IsNothing() => None_vt()
end

fn is_dir_node(id: NodeId):<1> bool =
    case+ node_is(id) of
    | IsDir() => true
    | IsFile() => false
    | IsLink() => false
    | IsNothing() => false

fn is_dir_at(path: string):<1> bool = is_dir_node(node_at(path, LinkFollowed()))

implement path_exists(path) =
    if is_answered(CallAsk()) then
        answer(node_at(path, LinkFollowed()) > NO_NODE)
    else
        answer(false)

implement path_is_dir(path) =
    if is_answered(CallAsk()) then
        answer(is_dir_at(path))
    else
        answer(false)

implement path_is_link(path) =
    if is_answered(CallAsk()) then
        case+ node_is(node_at(path, LinkItself())) of
        | IsLink() => answer(true)
        | IsFile() => answer(false)
        | IsDir() => answer(false)
        | IsNothing() => answer(false)
    else
        answer(false)

(* The size of what is at path: a directory has none of its own, and is told as 0. *)
fn size_at(path: string):<1> [r:int | r >= ~1; r <= SZ_MAX] int(r) =
    case+ file_bytes(path) of
    | ~Some_vt(b) => let
            val size = buf_len(b)
            val () = buf_free(b)
        in
            size
        end
    | ~None_vt() => if is_dir_at(path) then 0 else ~1

implement file_size(path) = let
    val size = (
        if is_answered(CallAsk()) then
            size_at(path)
        else
            ~1
    ): [r:int | r >= ~1] int(r)
    val () = call_ends()
in
    size
end

fn no_stamp():<> PathStamp =
    @{exists = false, seconds = 0LL, nanoseconds = 0, length = 0LL, device = 0ULL, inode = 0ULL}

(* The seconds of a time are the readings of the tree's clock. *)
fn stamp_at(path: string):<1> PathStamp = let
    val id = node_at(path, LinkFollowed())
    val size = size_at(path)
in
    case+ node_times(id) of
    | ~None_vt() => no_stamp()
    | ~Some_vt(times) =>
        if size < 0 then
            no_stamp()
        else
            @{
                exists = true,
                seconds = llint_of_any_int(times.modified),
                nanoseconds = 0,
                length = llint_of_any_int(size),
                device = 1ULL,
                inode = g0int2uint_int_ullint(id)
            }
end

implement path_stamp(path) = let
    val stamp = (
        if is_answered(CallStamp()) then
            stamp_at(path)
        else
            no_stamp()
    ): PathStamp
    val () = call_ends()
in
    stamp
end

(* ---- Whole files --------------------------------------------------------------- *)

fn read_limited{l:int}(path: string, limit: int(l)):<1> TextFileResult =
    case+ file_bytes(path) of
    | ~None_vt() =>
        if is_dir_at(path) then
            TextFileError(IngressIoFailed())
        else
            TextFileError(IngressMissing())
    | ~Some_vt(b) =>
        if buf_len(b) > limit then let
            val () = buf_free(b)
        in
            TextFileError(IngressTooLarge())
        end else
            TextFile(b)

(* What the read r gave, unless the call failed. *)
fn read_ended(r: TextFileResult):<1> TextFileResult = let
    val () = call_ends()
in
    r
end

implement text_file_read_max(path, limit) =
    case+ call_begins(CallRead()) of
    | CallGoes() => read_ended(read_limited(path, limit))
    | CallFails() => read_ended(TextFileError(IngressIoFailed()))
    | CallNotAllowed() => read_ended(TextFileError(IngressMissing()))

implement text_file_read(path) = text_file_read_max(path, 2147483647)

fn head_kept{k:int}(r: TextFileResult, count: int(k)):<1> TextFileResult =
    case+ r of
    | ~TextFileError(e) => TextFileError(e)
    | ~TextFile(b) => let
            val () = (
                if count > 0 then
                    buf_truncate(b, count)
                else
                    buf_clear(b)
            ): void
        in
            TextFile(b)
        end

implement text_file_read_head(path, count) =
    case+ call_begins(CallRead()) of
    | CallGoes() => read_ended(head_kept(read_limited(path, SZ_MAX_VALUE), count))
    | CallFails() => read_ended(TextFileError(IngressIoFailed()))
    | CallNotAllowed() => read_ended(TextFileError(IngressMissing()))

(* ---- Effects ------------------------------------------------------------------- *)

(* The call that does a; one that fails does nothing. *)
fn effect_of(call: MemoryCall, a: MemoryAct):<1> Effected = let
    val took = (
        if is_answered(call) then
            memory_other(a)
        else let
            val () = act_free(a)
        in
            false
        end
    ): bool
    val () = call_ends()
in
    if took then
        EffectDone()
    else
        EffectFailed(IngressIoFailed())
end

implement write_file(path, b) = effect_of(CallWrite(), ActPuts(need_path(path), buf_clone(b, 1)))

implement create_empty_file(path) = effect_of(CallWrite(), ActPuts(need_path(path), need_path("")))

(* The first n bytes of the room of b, which holds them. *)
fn room_part{c,n:nat | n <= c}(b: !BufN(c), n: int(n)):<1> Buf = let
    var part: Buf = buf_make(1)
    val () = buf_append_range(part, b, 0, n)
in
    part
end

implement fs_write_buf(path, b, n) = let
    val () = buf_index_borrow(b)
    val room = bufn_capacity(b)
in
    if n <= room then let
        val part = room_part(b, n)
        val () = buf_unindex_borrow(b)
    in
        case+ effect_of(CallWrite(), ActPuts(need_path(path), part)) of
        | ~EffectDone() => 1
        | ~EffectFailed(_) => 0
    end else let
        val () = buf_unindex_borrow(b)
    in
        0
    end
end

implement make_dir(path) = effect_of(CallMakeDir(), ActMakesDir(need_path(path)))

implement rename_path(src, dst) =
    effect_of(CallRename(), ActRenames(need_path(src), need_path(dst)))

implement swap_paths(a, b) = effect_of(CallSwap(), ActSwaps(need_path(a), need_path(b)))

implement rename_new(src, dst) =
    effect_of(CallRenameNew(), ActRenamesNew(need_path(src), need_path(dst)))

implement unlink_file(path) = effect_of(CallUnlink(), ActUnlinks(need_path(path)))

implement remove_dir(path) = effect_of(CallRemoveDir(), ActRemovesDir(need_path(path)))

implement copy_file(src, dst) = effect_of(CallCopy(), ActCopies(need_path(src), need_path(dst)))

implement keep_birth_time(path, seconds, nanoseconds) =
    effect_of(CallKeep(), ActKeeps(need_path(path), seconds, nanoseconds))

(* ---- File times ------------------------------------------------------------------ *)

fn times_at(path: string):<1> Option_vt(NodeTimes) = node_times(node_at(path, LinkFollowed()))

implement birth_time(path, seconds, nanoseconds) =
    if is_answered(CallTimes()) then
        case+ times_at(path) of
        | ~None_vt() => answer(false)
        | ~Some_vt(times) => let
                val () = seconds := llint_of_any_int(times.born)
                val () = nanoseconds := 0
            in
                answer(true)
            end
    else
        answer(false)

fn keeping(k: BirthKeeping):<1> BirthKeeping = let
    val () = call_ends()
in
    k
end

implement kept_birth_time(path, seconds, nanoseconds) =
    if is_answered(CallTimes()) then
        case+ times_at(path) of
        | ~None_vt() => keeping(BirthNotKept())
        | ~Some_vt(times) => let
                val kept = times.kept
            in
                if kept.is_kept then let
                    val () = seconds := kept.seconds
                    val () = nanoseconds := kept.nanoseconds
                in
                    keeping(BirthKept())
                end else
                    keeping(BirthNotKept())
            end
    else
        keeping(BirthNotKept())

(* ---- Directories ----------------------------------------------------------------- *)

(* The handle of an open directory is its number, as an address nobody reads. *)
fn handle_of(number: Sz):<> [l:addr] ptr(l) = ptr1_add_gint<byte>(the_null_ptr, number)

(* The entry an open directory was opened as; NO_NODE for a handle nothing is open by. *)
fun handles_node{n:nat} .<n>. (xs: !Handles(n), d: ptr):<1> NodeId =
    case+ xs of
    | HandlesNil() => NO_NODE
    | HandlesCons(number, id, _, rest) =>
        if handle_of(number) = d then
            id
        else
            handles_node(rest, d)

(* The next name of a listing, and what it names. *)
datavtype NextName =
    | NameNone of ()
    | NameNext of (Buf, NodeKind)

(* What is there of an open directory after one more of its names was read. *)
vtypedef NamesRead = @{
    handles = OpenDirs,
    entry = NextName
}

(* xs before kept, in the other order. *)
fun handles_before{n,k:nat} .<n>. (xs: Handles(n), kept: Handles(k)):<1> OpenDirs =
    case+ xs of
    | ~HandlesNil() => kept
    | ~HandlesCons(number, id, names, rest) =>
        handles_before(rest, HandlesCons(number, id, names, kept))

(* The next name of the directory d; seen are the handles before those of xs. *)
fun handles_read{n,k:nat} .<n>. (xs: Handles(n), d: ptr, seen: Handles(k)):<1> NamesRead =
    case+ xs of
    | ~HandlesNil() => @{handles = handles_before(seen, HandlesNil()), entry = NameNone()}
    | ~HandlesCons(number, id, names, rest) =>
        if handle_of(number) = d then
            case+ names of
            | ~NamesNil() => let
                    val all = handles_before(seen, HandlesCons(number, id, NamesNil(), rest))
                in
                    @{handles = all, entry = NameNone()}
                end
            | ~NamesCons(name, is, others) => let
                    val all = handles_before(seen, HandlesCons(number, id, others, rest))
                in
                    @{handles = all, entry = NameNext(name, is)}
                end
        else
            handles_read(rest, d, HandlesCons(number, id, names, seen))

(* The handles without that of d. *)
fun handles_without{n,k:nat} .<n>. (xs: Handles(n), d: ptr, kept: Handles(k)):<1> OpenDirs =
    case+ xs of
    | ~HandlesNil() => kept
    | ~HandlesCons(number, id, names, rest) =>
        if handle_of(number) = d then let
            val () = names_free(names)
        in
            handles_without(rest, d, kept)
        end else
            handles_without(rest, d, HandlesCons(number, id, names, kept))

(* The directory id is open from now on by the number of the call that opens it. *)
fn dir_opened(id: NodeId):<1> [l:addr] ptr(l) = let
    val number = memory_calls()
    val (tree_lent | tree) = tree_lent()
    prval (tree_at, tree_back) = tree_lent
    val names = tree_names(!tree, id)
    prval () = tree_back(tree_at)
    val (lent | handles) = handles_lent()
    prval (at, give_back) = lent
    val () = !handles := HandlesCons(number, id, names, !handles)
    prval () = give_back(at)
in
    handle_of(number)
end

fn not_there(d: &ptr? >> ptr(null)):<1> DirOpening(null) = let
    val () = d := the_null_ptr
    val () = call_ends()
in
    DirIsAbsent()
end

(* Opens the entry id when it is a directory. *)
fn opening_of(id: NodeId, d: &ptr? >> ptr(l)):<1> #[l:agez] DirOpening(l) =
    if is_dir_node(id) then let
        val handle = dir_opened(id)
    in
        if handle > the_null_ptr then let
            val () = d := handle
            val () = call_ends()
        in
            DirIsOpen()
        end else
            not_there(d)
    end else
        not_there(d)

fn not_opened(d: &ptr? >> ptr(null)):<1> DirOpening(null) = let
    val () = d := the_null_ptr
    val () = call_ends()
in
    DirNotOpened(IngressIoFailed())
end

implement open_dir(path, d) =
    if is_answered(CallOpenDir()) then
        opening_of(node_at(path, LinkFollowed()), d)
    else
        not_opened(d)

fn handle_node(dir: ptr):<1> NodeId = let
    val (lent | handles) = handles_lent()
    prval (at, give_back) = lent
    val id = handles_node(!handles, dir)
    prval () = give_back(at)
in
    id
end

(* The path of the entry name of the open directory dir; none when that directory is gone. *)
fn path_in(dir: ptr, name: string):<1> Option_vt(Buf) =
    if dir > the_null_ptr then let
        val id = handle_node(dir)
    in
        case+ node_is(id) of
        | IsNothing() => None_vt()
        | IsFile() => None_vt()
        | IsLink() => None_vt()
        | IsDir() => let
                val (lent | tree) = tree_lent()
                prval (at, give_back) = lent
                val above = tree_path(!tree, id)
                prval () = give_back(at)
                val path = need_path_in(buf_cstr(above), name)
                val () = buf_free(above)
            in
                Some_vt(path)
            end
    end else
        Some_vt(need_path(name))

fn node_in(dir: ptr, name: string):<1> NodeId =
    case+ path_in(dir, name) of
    | ~None_vt() => NO_NODE
    | ~Some_vt(path) => let
            val id = node_at(buf_cstr(path), LinkItself())
            val () = buf_free(path)
        in
            id
        end

implement open_dir_in(dir, name, d) =
    if is_answered(CallOpenDir()) then
        opening_of(node_in(dir, name), d)
    else
        not_opened(d)

implement dir_close(d) = let
    val (lent | handles) = handles_lent()
    prval (at, give_back) = lent
    val () = !handles := handles_without(!handles, d, HandlesNil())
    prval () = give_back(at)
in
end

implement unlink_in(dir, name) =
    case+ path_in(dir, name) of
    | ~None_vt() => EffectFailed(IngressIoFailed())
    | ~Some_vt(path) => effect_of(CallUnlink(), ActUnlinks(path))

implement remove_dir_in(dir, name) =
    case+ path_in(dir, name) of
    | ~None_vt() => EffectFailed(IngressIoFailed())
    | ~Some_vt(path) => effect_of(CallRemoveDir(), ActRemovesDir(path))

fn bytes_put{c,m:nat}(dst: !BufN(c), text: !BufN(m)):<1> bool = let
    val size = bufn_len(text)
in
    if size < bufn_capacity(dst) then let
        val () = bufn_copy(dst, 0, text, 0, size)
        val () = bufn_set(dst, size, 0)
    in
        true
    end else
        false
end

(* text at the start of dst, and a NUL: whether the room holds both. *)
fn c_string_put{c:nat}(dst: !BufN(c), text: !Buf):<1> bool = let
    val () = buf_index_borrow(text)
    val whole = bytes_put(dst, text)
    val () = buf_unindex_borrow(text)
in
    whole
end

fn entry_told(kind: NodeKind):<1> DirNext =
    case+ kind of
    | NodeDir() => DirNextSub()
    | NodeFile() => DirNextFile()
    | NodeLink() => DirNextFile()

fn next_told(told: DirNext):<1> DirNext = let
    val () = call_ends()
in
    told
end

fn next_name(d: ptr):<1> NextName = let
    val (lent | handles) = handles_lent()
    prval (at, give_back) = lent
    val read = handles_read(!handles, d, HandlesNil())
    val () = !handles := read.handles
    prval () = give_back(at)
in
    read.entry
end

implement dir_next_entry(d, name, _) =
    if is_answered(CallNextEntry()) then
        case+ next_name(d) of
        | ~NameNone() => next_told(DirNextEnd())
        | ~NameNext(own, kind) => let
                val whole = c_string_put(name, own)
                val () = buf_free(own)
            in
                if whole then
                    next_told(entry_told(kind))
                else
                    next_told(DirNextFailed(IngressIoFailed()))
            end
    else
        next_told(DirNextFailed(IngressIoFailed()))

(* ---- The unsaved copies and other directories ------------------------------------- *)

macdef COPIES_FOLDER = "/unsaved-copies"

(* A copy is named after the last COPY_NAME_MAX bytes of the note's path, a byte 1 for each '/'. *)
macdef COPY_NAME_MAX = 200

fun name_pushed{n:nat | n <= SZ_MAX}{i:nat | i <= n} .<n-i>. (
    out: &Buf >> _,
    path: !BufN(n),
    size: natLte(n),
    i: int(i)
):<1> void =
    if i < size then let
        val v = bufn_get(path, i)
        val () = buf_push(out, (if v = 47 then 1 else v): ByteValue)
    in
        name_pushed(out, path, size, i + 1)
    end else
        ()

fn copy_named{n:nat | n <= SZ_MAX}(out: &Buf >> _, path: !BufN(n)):<1> void = let
    val size = bufn_len(path)
    val start = (
        if size > COPY_NAME_MAX then
            size - COPY_NAME_MAX
        else
            0
    ): natLte(n)
    val () = buf_push_cstr(out, COPIES_FOLDER)
    val () = buf_push(out, 47)
in
    name_pushed(out, path, size, start)
end

implement vfs_name_of(path) = let
    val whole = need_path(path)
    var out: Buf = buf_make(16)
    val () = buf_index_borrow(whole)
    val () = copy_named(out, whole)
    val () = buf_unindex_borrow(whole)
    val none = buf_len(whole) = 0
    val () = buf_free(whole)
    val () = (if none then buf_clear(out) else ()): void
    val () = buf_terminate(out)
    val () = buf_clear(out)
in
    out
end

implement vfs_path_of(path) = let
    val () =
        if cstr_is_empty(path) then
            ()
        else
            (* a folder already there is the usual failure *)
            effect_free(make_dir(COPIES_FOLDER))
in
    vfs_name_of(path)
end

(* The root is the working directory. *)
implement working_directory(dst, n) =
    if n > 1 then let
        val () = bufn_set(dst, 0, 47)
        val () = bufn_set(dst, 1, 0)
    in
        true
    end else
        false

(* The first free name of "/self-test-a", "/self-test-aa", ... becomes the new directory. *)
fun temp_dir_made{k:nat} .<k>. (left: int(k), path: &Buf >> _):<1> bool =
    if left = 0 then
        false
    else let
        val () = buf_push(path, 97)
        val () = buf_terminate(path)
    in
        if node_at(buf_cstr(path), LinkItself()) > NO_NODE then
            temp_dir_made(left - 1, path)
        else
            case+ make_dir(buf_cstr(path)) of
            | ~EffectDone() => true
            | ~EffectFailed(_) => false
    end

(* The path in dst, or an empty one when there is no directory or no room for its path. *)
fn temp_dir_told{c:nat}(dst: !BufN(c), path: !Buf, made: bool):<1> bool = let
    val none = need_path("")
    val told = (if made then c_string_put(dst, path) else false): bool
    val emptied = (if told then true else c_string_put(dst, none)): bool
    val () = buf_free(none)
in
    told andalso emptied
end

implement make_temp_dir(dst) = let
    var path: Buf = need_path("/self-test-")
    val made = temp_dir_made(100, path)
    val () = buf_index_borrow(dst)
    val told = temp_dir_told(dst, path, made)
    val () = buf_unindex_borrow(dst)
    val () = buf_free(path)
in
    if told then
        EffectDone()
    else
        EffectFailed(IngressIoFailed())
end
