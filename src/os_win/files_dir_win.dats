(* Directories (os/files.sats): opened by a path or by a name in one that is open, read entry by entry, and
   their entries removed by name. An entry is opened by its name in the open directory's own handle
   (NtCreateFile): the directory may change its name, or another take its place, and the one that was opened is meant.
   The calls of Win32 know paths alone. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "core_runtime/performance.sats"
staload "os/files.sats"
staload "os_win/handle.sats"
staload "os_win/wide.sats"
staload "os_win/files_c.sats"
staload "os_win/files_io.sats"
staload "os_win/files_path.sats"
staload "os_win/files_records.sats"
staload "os_win/files_text.sats"
#include "foundation/checked_ix.hats"

(* ---- An entry by its name -------------------------------------------------------------------- *)

(* What is asked of an entry, each word as NtCreateFile takes it. *)
typedef EntryWay = @{
    access = uint,
    options = uint
}

fn entry_opened{h:addr}(
    pf: !Held(h) | dir: ptr(h),
    name: !Wide,
    way: EntryWay
):<!ntm,!ref,!wrt> Opening = let
    val u = wide_units(name)
in
    (* always: a name that is one has at most 255 bytes *)
    if u > 255 then
        NotOpened(FaultNothing())
    else let
        val bytes = g0int2uint_int_usint(2 * u)
        var text: EntryName?
        val () = text.Length := bytes
        val () = text.MaximumLength := bytes
        val () = text.Buffer := wide_ptr(name)
        var asked: EntryAsked?
        val () = asked.Length := g0uint2uint_size_uint(sizeof<EntryAsked>)
        val () = asked.RootDirectory := dir
        val () = asked.ObjectName := addr@ text
        val () = asked.Attributes := OBJ_CASE_INSENSITIVE
        val () = asked.SecurityDescriptor := the_null_ptr
        val () = asked.SecurityQualityOfService := the_null_ptr
        var answer = @[ullint][2] (0ULL)
        var handle: ptr?
        prval opened = unit_v()
        val status = os_open_entry(
            opened | handle,
            way.access,
            asked,
            answer,
            the_null_ptr,
            0u,
            share_all(),
            FILE_OPEN,
            way.options,
            the_null_ptr,
            0u
        )
    in
        if status >= 0 then let
            prval Some_v(held) = opened
        in
            Opened(held | handle)
        end else let
            prval None_v() = opened
        in
            NotOpened(win_fault(os_error_of_status(status)))
        end
    end
end

(* The name of an entry for a call: no path leads out of the directory through it. *)
fn entry_name(name: string):<1> WideRead = let
    var text: Buf = buf_make(cstr_len(name))
    val () = buf_push_cstr(text, name)
    val read = (
        if name_is_sound(text) then
            wide_of(text)
        else
            WideRefused()
    ): WideRead
    val () = buf_free(text)
in
    read
end

(* ---- Listings ---------------------------------------------------------------------------------- *)

macdef AT_NEXT_RECORDS = ~1
macdef AT_END = ~2

(* The open directory's own memory; without any its handle is closed. *)
fn room_of{h:addr}(pf: Held(h) | handle: ptr(h)):<!wrt> [l:agez] ptr(l) = let
    val (given | room) = os_dir_room_new(LPTR, i2sz(DIR_MEMORY))
in
    if room > the_null_ptr then let
        prval Some_v(at) = given
        prval (head, records) = at
        val () = room->handle := handle
        val () = room->at := AT_NEXT_RECORDS
        val () = os_dir_lock_made((pf, (head, records)) | room)
    in
        room
    end else let
        prval None_v() = given
        val () = handle_close(pf | handle)
    in
        the_null_ptr
    end
end

(* The end of an open directory. *)
fn room_closed{l:agz}(room: ptr(l)):<!wrt> void = let
    val (lent | ()) = os_dir_lock_take(room)
    prval (held, at) = lent
    val () = handle_close(held | room->handle)
    (* memory that is not given back goes with the process *)
    val _ = os_dir_room_free(at | room)
in
end

implement dir_close(d) = let
    val room = os_dir_room_at(d)
in
    if room > the_null_ptr then room_closed(room)
end

(* How a directory whose entries are listed is opened. *)
fn listing_way(options: uint):<> EntryWay =
    @{
        access =
            g0uint_lor(FILE_LIST_DIRECTORY, g0uint_lor(FILE_READ_ATTRIBUTES, ACCESS_SYNCHRONIZE)),
        options = g0uint_lor(
            options,
            g0uint_lor(
                FILE_DIRECTORY_FILE,
                g0uint_lor(FILE_SYNCHRONOUS_IO_NONALERT, FILE_OPEN_FOR_BACKUP_INTENT)
            )
        )
    }

(* Why there is no listing, told to os/files.sats. *)
fn not_open(fault: WinFault):<> DirOpening(null) =
    case+ fault of
    | FaultNothing() => DirIsAbsent()
    | FaultNoName() => DirNotOpened(IngressIoFailed())
    | FaultHeld() => DirNotOpened(IngressIoFailed())
    | FaultRefused() => DirNotOpened(IngressIoFailed())
    | FaultUnknown() => DirNotOpened(IngressIoFailed())
    | FaultOther() => DirNotOpened(IngressIoFailed())

implement open_dir(path, d) = let
    val () = performance_note(PERF_FS_METADATA, 1)
    val way = @{
        access = g0uint_lor(FILE_LIST_DIRECTORY, FILE_READ_ATTRIBUTES),
        share = share_all(),
        how = OPEN_EXISTING,
        flags = FILE_FLAG_BACKUP_SEMANTICS
    }: OpenAs
in
    case+ open_path(path, way) of
    | ~NotOpened(fault) => let
            val () = d := the_null_ptr
        in
            not_open(fault)
        end
    | ~Opened(held | handle) => let
            val found = found_of(held | handle)
        in
            if found.directory then let
                val () = d := room_of(held | handle)
            in
                if d > the_null_ptr then
                    DirIsOpen()
                else
                    DirNotOpened(IngressIoFailed())
            end else let
                val () = handle_close(held | handle)
                val () = d := the_null_ptr
            in
                (* a file, or something that does not say what it is *)
                if found.exists then DirIsAbsent() else DirNotOpened(IngressIoFailed())
            end
        end
end

(* The same directory opened to be listed: by its name again, now through whatever the file system does behind
   a directory that is no link (the folders of a cloud drive are filled when they are opened so), and only when it is still the one
   that was looked at. *)
fn listing_through{h:addr}(
    pf: !Held(h) | dir: ptr(h),
    name: !Wide,
    seen: Found
):<!ntm,!ref,!wrt> [l:agez] ptr(l) =
    case+ entry_opened(pf | dir, name, listing_way(0u)) of
    | ~NotOpened(_) => the_null_ptr
    | ~Opened(held | handle) => let
            val found = found_of(held | handle)
            val same = found.device = seen.device andalso found.inode = seen.inode
        in
            if not(found.exists) then let
                val () = handle_close(held | handle)
            in
                the_null_ptr
            end else if same then
                room_of(held | handle)
            else let
                val () = handle_close(held | handle)
            in
                the_null_ptr
            end
        end

(* What the entry is, itself: a link is not followed. *)
fn entry_found{h:addr}(pf: !Held(h) | dir: ptr(h), name: !Wide):<!ntm,!ref,!wrt> Found = let
    val way = @{
        access = g0uint_lor(FILE_READ_ATTRIBUTES, ACCESS_SYNCHRONIZE),
        options = g0uint_lor(
            FILE_OPEN_REPARSE_POINT,
            g0uint_lor(FILE_SYNCHRONOUS_IO_NONALERT, FILE_OPEN_FOR_BACKUP_INTENT)
        )
    }: EntryWay
in
    case+ entry_opened(pf | dir, name, way) of
    | ~NotOpened(fault) => found_nothing(fault)
    | ~Opened(held | handle) => let
            val found = found_of(held | handle)
            val () = handle_close(held | handle)
        in
            found
        end
end

(* A directory in the open one; d is written, null when it is not open. *)
fn opened_below{h:addr}(
    pf: !Held(h) | dir: ptr(h),
    name: !Wide,
    d: &ptr? >> ptr(l)
):<!ntm,!ref,!wrt> #[l:agez] DirOpening(l) = let
    val seen = entry_found(pf | dir, name)
in
    if not(seen.exists) then let
        val () = d := the_null_ptr
    in
        not_open(seen.fault)
    end else if seen.link then let
        val () = d := the_null_ptr
    in
        DirNotOpened(IngressIoFailed())
    end else if not(seen.directory) then let
        val () = d := the_null_ptr
    in
        DirNotOpened(IngressIoFailed())
    end else let
        val () = d := listing_through(pf | dir, name, seen)
    in
        if d > the_null_ptr then
            DirIsOpen()
        else
            DirNotOpened(IngressIoFailed())
    end
end

(* Without an open directory name is a path: its entry is looked for in the directory it names, which is opened for
   that. A path of one part is an entry of the working directory. *)
fn path_opened(name: string, d: &ptr? >> ptr(l)):<1> #[l:agez] DirOpening(l) = let
    val found = found_at(name, LinkItself())
in
    if not(found.exists) then let
        val () = d := the_null_ptr
    in
        not_open(found.fault)
    end else if found.link then let
        val () = d := the_null_ptr
    in
        DirNotOpened(IngressIoFailed())
    end else
        open_dir(name, d)
end

fn opened_in{l0:agz}(
    room: ptr(l0),
    name: !Wide,
    d: &ptr? >> ptr(l)
):<1> #[l:agez] DirOpening(l) = let
    val (lent | ()) = os_dir_lock_take(room)
    prval (held, at) = lent
    val opening = opened_below(held | room->handle, name, d)
    val () = os_dir_lock_give((held, at) | room)
in
    opening
end

implement open_dir_in(dir, name, d) = let
    val () = performance_note(PERF_FS_METADATA, 1)
    val room = (
        if dir > the_null_ptr then
            os_dir_room_at(dir)
        else
            the_null_ptr
    ): [l:agez] ptr(l)
in
    if room > the_null_ptr then
        case+ entry_name(name) of
        | ~WideRefused() => let
                val () = d := the_null_ptr
            in
                DirIsAbsent()
            end
        | ~WideReady(w) => let
                val opening = opened_in(room, w, d)
                val () = wide_free(w)
            in
                opening
            end
    else
        path_opened(name, d)
end

(* ---- Removal ------------------------------------------------------------------------------------- *)

fn removed_in{l:agz}(room: ptr(l), name: !Wide, kind: Removal):<!ntm,!ref,!wrt> Effected = let
    val way = @{
        access = g0uint_lor(ACCESS_DELETE, g0uint_lor(FILE_READ_ATTRIBUTES, ACCESS_SYNCHRONIZE)),
        options = g0uint_lor(
            FILE_OPEN_REPARSE_POINT,
            g0uint_lor(FILE_SYNCHRONOUS_IO_NONALERT, FILE_OPEN_FOR_BACKUP_INTENT)
        )
    }: EntryWay
    val (lent | ()) = os_dir_lock_take(room)
    prval (held, at) = lent
    val opening = entry_opened(held | room->handle, name, way)
    val () = os_dir_lock_give((held, at) | room)
in
    case+ opening of
    | ~NotOpened(_) => EffectFailed(IngressIoFailed())
    | ~Opened(held | handle) => handle_removed(held | handle, kind)
end

fn removed_entry(dir: ptr, name: string, kind: Removal):<1> Effected = let
    val room = os_dir_room_at(dir)
in
    if room > the_null_ptr then
        case+ entry_name(name) of
        | ~WideRefused() => EffectFailed(IngressIoFailed())
        | ~WideReady(w) => let
                val removed = removed_in(room, w, kind)
                val () = wide_free(w)
            in
                removed
            end
    else
        EffectFailed(IngressIoFailed())
end

implement unlink_in(dir, name) =
    if dir > the_null_ptr then
        removed_entry(dir, name, RemovalOfFile())
    else
        unlink_file(name)

implement remove_dir_in(dir, name) =
    if dir > the_null_ptr then
        removed_entry(dir, name, RemovalOfDirectory())
    else
        remove_dir(name)

(* ---- The entries ------------------------------------------------------------------------------------ *)

(* FILE_FULL_DIR_INFO: where its words are and where its name starts. *)
macdef RECORD_ATTRIBUTES = 56
macdef RECORD_NAME_BYTES = 60
(* For a reparse point the size of its extended attributes is its tag. *)
macdef RECORD_TAG = 64

(* The word at o as the calls take it. *)
fn bits_at{o:nat | o + 4 <= DIR_ROOM_BYTES}(bytes: &RoomBytes, o: int(o)):<> uint = let
    val low = i2u(byte_nat(bytes.[o]) + 256 * byte_nat(bytes.[o + 1]))
    val high = i2u(byte_nat(bytes.[o + 2]) + 256 * byte_nat(bytes.[o + 3]))
in
    g0uint_lor(g0uint_lsl(high, 16), low)
end

(* A link is told as a file: it is none of the directories below this one. A reparse point whose tag is 0, which is none,
   may be one or not. *)
fn entry_told{o:nat | o + DIR_RECORD_HEAD <= DIR_ROOM_BYTES}(
    bytes: &RoomBytes,
    o: int(o)
):<> DirNext = let
    val attributes = bits_at(bytes, o + RECORD_ATTRIBUTES)
    val tag = bits_at(bytes, o + RECORD_TAG)
in
    if g0uint_land(attributes, FILE_ATTRIBUTE_DIRECTORY) = 0u then
        DirNextFile()
    else if g0uint_land(attributes, FILE_ATTRIBUTE_REPARSE_POINT) = 0u then
        DirNextSub()
    else if tag = 0u then
        DirNextUnknown()
    else if is_link_tag(attributes, tag) then
        DirNextFile()
    else
        DirNextSub()
end

(* What one record gave. *)
datatype RecordTold =
    (* its name is in the caller's room *)
    | RecordGiven
    (* "." or "..", or an entry that is passed over: passed says why *)
    | RecordPassed

(* 0 for none, else why an entry of the listing was passed over (files_c.sats DirHead). *)
macdef PASSED_LONG = 1
macdef PASSED_UNTOLD = 2

fn is_dots(name: !Buf):<> bool = let
    val size = buf_len(name)
in
    if size = 1 then
        buf_byte_is(name, 0, 46)
    else if size = 2 then
        buf_has_str_at(name, 0, "..")
    else
        false
end

(* The name goes into the room whole, or not at all. *)
fn name_given{c:nat | c >= 256}(name: !BufN(c), text: !Buf):<!wrt> bool =
    text_into(text, name, DIR_NAME_BYTES)

(* The name of k bytes at s of the room, to the caller's; passed says why an entry is passed over. *)
fn record_told{c:nat | c >= 256}{s,k:nat | s + k <= DIR_ROOM_BYTES}(
    bytes: &RoomBytes,
    s: int(s),
    k: int(k),
    name: !BufN(c),
    passed: &natLte(2) >> _
):<1> RecordTold =
    case+ name_at(bytes, s, k) of
    | ~NameUntold() => let
            val () = passed := PASSED_UNTOLD
        in
            RecordPassed()
        end
    | ~NameRead(text) => let
            val dots = is_dots(text)
            val given = (if dots then false else name_given(name, text)): bool
            val () = buf_free(text)
        in
            if given then
                RecordGiven()
            else if dots then
                RecordPassed()
            else let
                val () = passed := PASSED_LONG
            in
                RecordPassed()
            end
        end

(* The records of one listing that are looked at for one entry, at most: the two of dots, and those that are
   passed over. *)
macdef PASSES_MAX = 1000000

(* The end of a listing. An entry that was passed over is told once, before it. *)
fn end_told(passed: &natLte(2) >> _):<!wrt> DirNext = let
    val why = passed
    val () = passed := 0
in
    if why = PASSED_LONG then
        DirNextFailed(IngressTooLarge())
    else if why = PASSED_UNTOLD then
        DirNextFailed(IngressBadUtf8())
    else
        DirNextEnd()
end

(* What the system wrote is no listing, or one without an end: nothing more is read of it. *)
fn listing_broken{h:addr}(head: &DirHead(h) >> _):<!wrt> DirNext = let
    val () = head.at := AT_END
in
    DirNextFailed(IngressMalformed())
end

(* The next entry of the open directory, whose lock the caller has. *)
fun entry_next{c:nat | c >= 256}{h:addr}{b:nat} .<b,1>. (
    held: !Held(h) | head: &DirHead(h) >> _,
    records: &RoomBytes,
    name: !BufN(c),
    left: int(b)
):<1> DirNext = let
    val o = head.at
in
    if o >= 0 then let
        val next = record_next(records, DIR_ROOM_BYTES, DIR_RECORD_HEAD, o)
        val k = record_name_bytes(records, DIR_ROOM_BYTES, DIR_RECORD_HEAD, RECORD_NAME_BYTES, o)
    in
        if next < 0 then
            listing_broken(head)
        else if k < 0 then
            listing_broken(head)
        else let
            val () = head.at := (if next = 0 then AT_NEXT_RECORDS else next)
            val told = record_told(records, o + DIR_RECORD_HEAD, k, name, head.passed)
        in
            case+ told of
            | RecordGiven() => entry_told(records, o)
            | RecordPassed() =>
                if left > 0 then
                    entry_next(held | head, records, name, left - 1)
                else
                    listing_broken(head)
        end
    end else if o = AT_END then
        end_told(head.passed)
    else
        records_asked(held | head, records, name, left)
end

and records_asked{c:nat | c >= 256}{h:addr}{b:nat} .<b,0>. (
    held: !Held(h) | head: &DirHead(h) >> _,
    records: &RoomBytes,
    name: !BufN(c),
    left: int(b)
):<1> DirNext =
    if left > 0 then let
        val got =
            os_dir_records(held | head.handle, FileFullDirectoryInfo, records, i2u(DIR_ROOM_BYTES))
    in
        if int_word(got) <> 0 then let
            val () = head.at := 0
        in
            entry_next(held | head, records, name, left - 1)
        end else let
            val error = os_last_error()
            val () = head.at := AT_END
        in
            if error = ERROR_NO_MORE_FILES then
                end_told(head.passed)
            else
                DirNextFailed(IngressIoFailed())
        end
    end else
        listing_broken(head)

implement dir_next_entry(d, name, _) = let
    val room = os_dir_room_at(d)
in
    if room > the_null_ptr then let
        val (lent | ()) = os_dir_lock_take(room)
        prval (held, at) = lent
        prval (head, bytes) = at
        val records = ptr_add<byte>(room, DIR_RECORDS_AT)
        val told = entry_next(held | !room, !records, name, PASSES_MAX)
        val () = os_dir_lock_give((held, (head, bytes)) | room)
    in
        told
    end else
        (* nothing was opened: there is nothing to read *)
        DirNextEnd()
end
