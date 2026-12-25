(* ingress/note_recovery.sats: what a save left beside a note is removed or becomes a note. *)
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
staload "os/beside_names.sats"
staload "os/cstr.sats"
staload "os/diag.sats"
staload "os/files.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/note_recovery.sats"
#include "ingress/ingress_door.hats"

implement recovered_free(xs) = let
    fun walk{n:nat} .<n>. (xs: Recovered(n)): void =
        case+ xs of
        | ~RecoveredNil() => ()
        | ~RecoveredCons(path, rest) => let
                val () = buf_free(path)
            in
                walk(rest)
            end
in
    walk(xs)
end

(* ---- What a file holds ------------------------------------------------------------------- *)

macdef BASE_MARK = ".base"

implement base_beside(copy) = let
    val whole = need_path(buf_cstr(copy))
    val () = buf_free(copy)
    var out: Buf = buf_make(buf_len(whole) + cstr_len(BASE_MARK))
    val () = append_whole(out, whole)
    val () =
        if buf_len(whole) > 0 then
            buf_push_cstr(out, BASE_MARK)
        else
            ()
    val () = buf_free(whole)
    val () = buf_terminate(out)
in
    out
end

implement forget_copy(path) =
    if path_exists(path) then (
        case+ unlink_file(path) of
        | ~EffectDone() => ()
        | ~EffectFailed(_) => report_failure("vfs_unlink", path)
    ) else
        ()

fun is_same(a: !Buf, b: !Buf): bool = let
    val n = buf_len(b)
in
    if buf_len(a) = n then
        buf_range_eq(a, 0, b, 0, n)
    else
        false
end

(* A file that is there and cannot be read may hold anything. *)
implement file_holds(pf | path, bytes) =
    case+ ingress_read_file(pf | path, INGRESS_NOTE_MAX_BYTES) of
    | ~FileBytes(now) => let
            val same = is_same(now, bytes)
            val () = buf_free(now)
        in
            if same then HoldsThem() else HoldsOthers()
        end
    | ~FileMissing() => HoldsNone()
    | ~FileRejected(e) => let
            val () = ingress_reject("note_replace", e, "not_compared")
        in
            HoldsOthers()
        end

implement is_free(pf | path) =
    if path_exists(path) then
        false
    else if path_is_link(path) then
        false
    else
        case+ ingress_read_file(pf | path, INGRESS_NOTE_MAX_BYTES) of
        | ~FileMissing() => true
        | ~FileBytes(b) => let
                val () = buf_free(b)
            in
                false
            end
        | ~FileRejected(e) => let
                val () = ingress_reject("note_replace", e, "not_replaced")
            in
                false
            end

fun holds_them(pf: !Ingress | path: string, bytes: !Buf): bool =
    case+ file_holds(pf | path, bytes) of
    | HoldsThem() => true
    | HoldsOthers() => false
    | HoldsNone() => false

(* The path of a copy that has none (a note without a path) names no file. *)
fun copy_holds(pf: !Ingress | copy: Buf, bytes: !Buf): bool = let
    val same = (
        if cstr_is_empty(buf_cstr(copy)) then
            false
        else
            holds_them(pf | buf_cstr(copy), bytes)
    ): bool
    val () = buf_free(copy)
in
    same
end

(* Where else the bytes of a file left beside a note are. *)
datatype Elsewhere =
    (* in the note, or they are the base of its unsaved copy: the text that the copy replaced *)
    | ElsewhereSafe
    (* in the unsaved copy alone, which may be in memory (os/files.sats vfs_name_of) *)
    | ElsewhereInCopy
    | ElsewhereNot

(* The unsaved copy and its base are read again only for a note that is there. *)
fun elsewhere(pf: !Ingress | note: string, bytes: !Buf): Elsewhere =
    if holds_them(pf | note, bytes) then
        ElsewhereSafe()
    else if not(path_exists(note)) then
        ElsewhereNot()
    else if copy_holds(pf | base_beside(vfs_name_of(note)), bytes) then
        ElsewhereSafe()
    else if copy_holds(pf | vfs_name_of(note), bytes) then
        ElsewhereInCopy()
    else
        ElsewhereNot()

(* ---- The name of a recovered note ---------------------------------------------------------- *)

(* The bytes of the longest file name every system takes. *)
macdef NAME_BYTES_MAX = 255

(* A '.' and what follows it are taken as the kind of a file up to this many bytes; a longer end, or one with
   a space in it, is part of the name. *)
stadef KIND_BYTES_MAX = 16

macdef KIND_BYTES_MAX = 16

(* How the first name tried is made; every later one has a number. *)
datatype Naming =
    (* "<note> (kurtarılan).md" *)
    | NamedAfterNote
    (* the note's name with a number alone: it is one the program made up *)
    | NamedNumbered

(* Which of the names, from 1 on. *)
stadef NAMES_MAX = 999

macdef NAMES_MAX = 999

typedef NameNumber = [n:pos | n <= NAMES_MAX] int(n)

fun number_digits(b: &Buf >> _, v: NameNumber): void = let
    val () = if v >= 100 then buf_push(b, 48 + v / 100)
    val () = if v >= 10 then buf_push(b, 48 + v / 10 % 10)
in
    buf_push(b, 48 + v % 10)
end

(* What stands between the name and its kind. *)
fun mark_of(naming: Naming, number: NameNumber): Buf = let
    var mark: Buf = buf_make(32)

    fun number_put(mark: &Buf >> _, number: NameNumber): void =
        if number > 1 then let
            val () = buf_push(mark, 32)
        in
            number_digits(mark, number)
        end else
            ()

    val () = (
        case+ naming of
        | NamedAfterNote() => let
                val () = buf_push_cstr(mark, " (kurtarılan")
                val () = number_put(mark, number)
            in
                buf_push(mark, 41)
            end
        | NamedNumbered() => number_put(mark, number)
    ): void
in
    mark
end

(* Where the kind of the file whose name is [f, t) starts, t when it has none: a name that starts with its
   only '.' has none. *)
fun kind_start{n:nat | n <= SZ_MAX}{f,i,t:nat | f <= i; i <= t; t <= n} .<i>. (
    b: !BufN(n),
    f: int(f),
    i: int(i),
    t: int(t)
): [r:nat | f <= r; r <= t] int(r) =
    if i <= f + 1 then
        t
    else if t - i >= KIND_BYTES_MAX then
        t
    else let
        val byte = bufn_get(b, i - 1)
    in
        if byte = 46 then
            i - 1
        else if byte = 32 then
            t
        else
            kind_start(b, f, i - 1, t)
    end

(* The end of the name [f, t) cut to room bytes, whole characters. *)
fun cut_end{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t <= n}(
    b: !BufN(n),
    f: int(f),
    t: int(t),
    room: Nat
): [r:nat | f <= r; r <= t] int(r) =
    if t - f > room then
        character_start(b, f, f + room)
    else
        t

fun name_put{n:nat | n <= SZ_MAX}(out: &Buf >> _, note: !BufN(n), mark: !Buf): void = let
    val size = bufn_len(note)
    val start = min(last_part(note), size)
    val kind = kind_start(note, start, size, size)
    val taken = size - kind + buf_len(mark)
    val room = (
        if taken < NAME_BYTES_MAX then
            NAME_BYTES_MAX - taken
        else
            0
    ): Nat
    val stop = cut_end(note, start, kind, room)
    val () = buf_append_range(out, note, 0, stop)
    val () = append_whole(out, mark)
in
    buf_append_range(out, note, kind, size - kind)
end

fun recovered_path(note: !Buf, naming: Naming, number: NameNumber): Buf = let
    val mark = mark_of(naming, number)
    var out: Buf = buf_make(buf_len(note) + 32)
    val () = buf_index_borrow(note)
    val () = name_put(out, note, mark)
    val () = buf_unindex_borrow(note)
    val () = buf_free(mark)
    val () = buf_terminate(out)
in
    out
end

(* ---- One file ------------------------------------------------------------------------------- *)

(* What the file at place holds; not told when it cannot be read or is no note by its size. *)
datavtype Bytes =
    | BytesOf of (Buf)
    | BytesUntold of ()

fun bytes_free(bytes: Bytes): void =
    case+ bytes of
    | ~BytesOf(b) => buf_free(b)
    | ~BytesUntold() => ()

fun is_copy_of(pf: !Ingress | path: string, bytes: !Bytes): bool =
    case+ bytes of
    | BytesOf(b) => holds_them(pf | path, b)
    | BytesUntold() => false

fun recovered_told(place: string, path: Buf): Settled = let
    val () = println!("event=note_recovered path=", buf_cstr(path), " from=", place)
in
    SettledAs(path)
end

fun stays_told(place: string): Settled = let
    val () = report_failure("note_recovery", place)
in
    SettledStays()
end

(* The note's own creation time goes with its bytes (os/files.sats kept_birth_time). *)
fun creation_carried(place: string, to: string): void = let
    var seconds: llint = 0LL
    var nanoseconds: SubSecond = 0
in
    case+ kept_birth_time(place, seconds, nanoseconds) of
    | BirthKept() => effect_free(keep_birth_time(to, seconds, nanoseconds))
    | BirthNotKept() => ()
    | BirthNoTimeRecord() => ()
end

implement name_taken(place, to) =
    case+ rename_new(place, to) of
    | ~EffectDone() => NameMoved()
    | ~EffectFailed(_) =>
        case+ copy_file(place, to) of
        | ~EffectDone() => let
                val () = creation_carried(place, to)
                val () = forget_copy(place)
            in
                NameCopied()
            end
        | ~EffectFailed(e) => NameNot(e)

(* The file at place gets the first name from number on that nothing has. *)
fun name_found{k:pos | k <= NAMES_MAX} .<NAMES_MAX-k>. (
    pf: !Ingress | place: string,
    note: !Buf,
    naming: Naming,
    number: int(k),
    bytes: !Bytes
): Settled = let
    val path = recovered_path(note, naming, number)
in
    case+ name_taken(place, buf_cstr(path)) of
    | ~NameMoved() => recovered_told(place, path)
    | ~NameCopied() => recovered_told(place, path)
    | ~NameNot(_) =>
        if is_free(pf | buf_cstr(path)) then let
            val () = buf_free(path)
        in
            stays_told(place)
        end else let
            val is_there = is_copy_of(pf | buf_cstr(path), bytes)
            val () = buf_free(path)
        in
            if is_there then let
                val () = forget_copy(place)
            in
                SettledNothing()
            end else if number < NAMES_MAX then
                name_found(pf | place, note, naming, number + 1, bytes)
            else
                stays_told(place)
        end
end

fun named(pf: !Ingress | place: string, note: string, naming: Naming, bytes: Bytes): Settled = let
    val note = need_path(note)
    val settled = name_found(pf | place, note, naming, 1, bytes)
    val () = buf_free(note)
    val () = bytes_free(bytes)
in
    settled
end

fun settled_as(pf: !Ingress | place: string, note: string, naming: Naming): Settled =
    case+ ingress_read_file(pf | place, INGRESS_NOTE_MAX_BYTES) of
    | ~FileBytes(b) => (
            case+ elsewhere(pf | note, b) of
            | ElsewhereSafe() => let
                    val () = buf_free(b)
                    val () = forget_copy(place)
                in
                    SettledNothing()
                end
            | ElsewhereInCopy() => let
                    val () = buf_free(b)
                in
                    SettledWaits()
                end
            | ElsewhereNot() => named(pf | place, note, naming, BytesOf(b))
        )
    | ~FileRejected(e) => let
            val () = ingress_reject("note_recovery", e, "not_compared")
        in
            named(pf | place, note, naming, BytesUntold())
        end
    | ~FileMissing() =>
        (* also said of a file that may not be opened *)
        if path_exists(place) then
            named(pf | place, note, naming, BytesUntold())
        else
            SettledNothing()

(* What a swap took away gets the name of its note back when nothing has it: the note is then nowhere else. *)
fun settled_back(pf: !Ingress | place: string, note: string): Settled = let
    val own = need_path(note)
in
    case+ name_taken(place, note) of
    | ~NameMoved() => recovered_told(place, own)
    | ~NameCopied() => recovered_told(place, own)
    | ~NameNot(_) => let
            val () = buf_free(own)
        in
            settled_as(pf | place, note, NamedAfterNote())
        end
end

implement beside_settled(pf | place, note, use) =
    case+ use of
    | BesideNew() => let
            val () = forget_copy(place)
        in
            SettledNothing()
        end
    | BesideStaged() => settled_as(pf | place, note, NamedAfterNote())
    | BesideOld() => settled_back(pf | place, note)

(* ---- Every folder of a vault --------------------------------------------------------------- *)

(* The room of an entry's name (os/files.sats DIR_NAME_BYTES). *)
#define NAME_ROOM 256

(* The one name earlier versions gave such a file, whichever note it was for. *)
macdef EARLIER_NAME = ".anthracite.tmp"
macdef EARLIER_NOTE = "kurtarılan not.md"
(* The kind of a note whose name was cut in the name of the file beside it. *)
macdef NOTE_KIND = ".md"

(* The folders of one walk (a tree that loops has no end of its own). *)
macdef WALK_FOLDERS = 1000000

datavtype Paths(int) =
    | PathsNil(0) of ()
    | {n:nat} PathsCons(n + 1) of (Buf, Paths(n))

vtypedef AnyPaths = [n:nat] Paths(n)

fun paths_free{n:nat} .<n>. (xs: Paths(n)): void =
    case+ xs of
    | ~PathsNil() => ()
    | ~PathsCons(p, rest) => let
            val () = buf_free(p)
        in
            paths_free(rest)
        end

fun cut_told(e: IngressError): void = ingress_reject("note_recovery", e, "dir_listing_cut")

(* The bytes of the C string in the room. *)
fun name_length{i:nat | i <= NAME_ROOM} .<NAME_ROOM-i>. (
    room: !BufN(NAME_ROOM),
    i: int(i)
): natLte(NAME_ROOM) =
    if i >= NAME_ROOM then
        i
    else if bufn_get(room, i) = 0 then
        i
    else
        name_length(room, i + 1)

fun name_in(room: !BufN(NAME_ROOM)): Buf = let
    val size = name_length(room, 0)
    var name: Buf = buf_make(size)
    val () = buf_append_range(name, room, 0, size)
    val () = buf_terminate(name)
in
    name
end

fun is_left_name(name: !Buf): bool =
    case+ beside_read(name) of
    | ~BesideIs(_, kept) => let
            val () = buf_free(kept)
        in
            true
        end
    | ~BesideIsNot() => cstr_same(buf_cstr(name), EARLIER_NAME)

(* What a listing tells of an entry. *)
datatype EntryIs =
    | EntryFolder
    | EntryFile
    | EntryUntold

(* The entry in the room goes to the names a save left, to the folders below, or nowhere. *)
fun entry_met(
    dir: !Buf,
    room: !BufN(NAME_ROOM),
    is: EntryIs,
    folders: &AnyPaths >> _,
    beside: &AnyPaths >> _
): void = let
    fun file_met(room: !BufN(NAME_ROOM), beside: &AnyPaths >> _): void = let
        val name = name_in(room)
    in
        if is_left_name(name) then
            beside := PathsCons(name, beside)
        else
            buf_free(name)
    end

    fun folder_met(dir: !Buf, room: !BufN(NAME_ROOM), folders: &AnyPaths >> _): void = let
        val name = name_in(room)
        val path = child_of_name(dir, name)
        val () = buf_free(name)
    in
        folders := PathsCons(path, folders)
    end

    val is_dot = bufn_get(room, 0) = 46
in
    case+ is of
    | EntryFolder() =>
        if is_dot then
            ()
        else
            folder_met(dir, room, folders)
    | EntryFile() => if is_dot then file_met(room, beside) else ()
    | EntryUntold() =>
        (* one that is no folder does not open as one, and that is no cut listing: it is asked first *)
        if is_dot then
            file_met(room, beside)
        else let
            val name = name_in(room)
            val path = child_of_name(dir, name)
            val () = buf_free(name)
        in
            if path_is_dir(buf_cstr(path)) then
                folders := PathsCons(path, folders)
            else
                buf_free(path)
        end
end

(* The entries of an open folder, at most left of them. *)
fun listing_read{k:nat} .<k>. (
    left: int(k),
    listing: ptr,
    dir: !Buf,
    room: !BufN(NAME_ROOM),
    folders: &AnyPaths >> _,
    beside: &AnyPaths >> _
): void =
    if left = 0 then
        cut_told(IngressTooLarge())
    else
        case+ dir_next_entry(listing, room, NAME_ROOM) of
        | ~DirNextEnd() => ()
        | ~DirNextFailed(e) => cut_told(e)
        | ~DirNextFile() => let
                val () = entry_met(dir, room, EntryFile(), folders, beside)
            in
                listing_read(left - 1, listing, dir, room, folders, beside)
            end
        | ~DirNextSub() => let
                val () = entry_met(dir, room, EntryFolder(), folders, beside)
            in
                listing_read(left - 1, listing, dir, room, folders, beside)
            end
        | ~DirNextUnknown() => let
                val () = entry_met(dir, room, EntryUntold(), folders, beside)
            in
                listing_read(left - 1, listing, dir, room, folders, beside)
            end

(* ---- Whose file it is ---- *)

(* A name shorter than this is whole in the name of the file beside it: a longer one may have been cut. *)
macdef SURELY_WHOLE_BYTES = BESIDE_NAME_BYTES - 3

(* Whether name, which keeps kept bytes of the name it was made from, is one of whole's: all but its number. *)
fun is_made_from(name: !Buf, kept: Sz, whole: !Buf, use: BesideFor): bool = let
    val made = path_beside(buf_cstr(whole), use, 0)
    val size = buf_len(name)
    (* behind the number: a '-', the name, ".tmp" *)
    val past = size - kept - 5
    val same = (
        if buf_len(made) <> size then
            false
        else if past < 3 then
            false
        else if buf_range_eq(name, 0, made, 0, past - 3) then
            buf_range_eq(name, past, made, past, size - past)
        else
            false
    ): bool
    val () = buf_free(made)
in
    same
end

(* The entry of the open folder that name was made from. *)
fun maker_listed{k:nat} .<k>. (
    left: int(k),
    listing: ptr,
    room: !BufN(NAME_ROOM),
    name: !Buf,
    kept: Sz,
    use: BesideFor
): Option_vt(Buf) =
    if left = 0 then
        None_vt()
    else let
        val is_entry = (
            case+ dir_next_entry(listing, room, NAME_ROOM) of
            | ~DirNextEnd() => false
            | ~DirNextFailed(e) => let
                    val () = cut_told(e)
                in
                    false
                end
            | ~DirNextFile() => true
            | ~DirNextSub() => true
            | ~DirNextUnknown() => true
        ): bool
    in
        if not(is_entry) then
            None_vt()
        else if name_length(room, 0) < kept then
            maker_listed(left - 1, listing, room, name, kept, use)
        else let
            val entry = name_in(room)
        in
            if is_made_from(name, kept, entry, use) then
                Some_vt(entry)
            else let
                val () = buf_free(entry)
            in
                maker_listed(left - 1, listing, room, name, kept, use)
            end
        end
    end

fun maker_in(dir: !Buf, name: !Buf, kept: Sz, use: BesideFor): Option_vt(Buf) = let
    var listing: ptr?
in
    case+ open_dir(buf_cstr(dir), listing) of
    | ~DirIsAbsent() => None_vt()
    | ~DirNotOpened(e) => let
            val () = cut_told(e)
        in
            None_vt()
        end
    | ~DirIsOpen() => let
            val room = bufn_make(NAME_ROOM)
            val maker = maker_listed(DIR_ENTRIES_MAX, listing, room, name, kept, use)
            val () = bufn_free(room)
            val () = dir_close(listing)
        in
            maker
        end
end

(* The name of the note that name was made for, from the part of it that name keeps (consumed). A cut one is
   looked for in the folder; when the note is not there any more, the part stands for it, as a note's. *)
fun maker_name(dir: !Buf, name: !Buf, kept: Buf, use: BesideFor): Buf =
    if buf_len(kept) < SURELY_WHOLE_BYTES then
        kept
    else if is_made_from(name, buf_len(kept), kept, use) then
        kept
    else
        case+ maker_in(dir, name, buf_len(kept), use) of
        | ~Some_vt(whole) => let
                val () = buf_free(kept)
            in
                whole
            end
        | ~None_vt() => let
                var part: Buf = kept
                val () = buf_push_cstr(part, NOTE_KIND)
                val () = buf_terminate(part)
            in
                part
            end

fun left_settled(pf: !Ingress | dir: !Buf, name: !Buf): Settled = let
    val place = child_of_name(dir, name)
    val settled = (
        if path_is_link(buf_cstr(place)) then
            (* no save makes one *)
            SettledNothing()
        else
            case+ beside_read(name) of
            | ~BesideIs(use, kept) => let
                    val maker = maker_name(dir, name, kept, use)
                    val note = child_of_name(dir, maker)
                    val () = buf_free(maker)
                    val settled = beside_settled(pf | buf_cstr(place), buf_cstr(note), use)
                    val () = buf_free(note)
                in
                    settled
                end
            | ~BesideIsNot() => let
                    val earlier = need_path(EARLIER_NOTE)
                    val note = child_of_name(dir, earlier)
                    val () = buf_free(earlier)
                    val settled = settled_as(pf | buf_cstr(place), buf_cstr(note), NamedNumbered())
                    val () = buf_free(note)
                in
                    settled
                end
    ): Settled
    val () = buf_free(place)
in
    settled
end

fun all_settled{n:nat} .<n>. (
    pf: !Ingress | dir: !Buf,
    names: Paths(n),
    found: &RecoveredNotes >> _
): void =
    case+ names of
    | ~PathsNil() => ()
    | ~PathsCons(name, rest) => let
            val () = (
                case+ left_settled(pf | dir, name) of
                | ~SettledAs(path) => found := RecoveredCons(path, found)
                | ~SettledNothing() => ()
                | ~SettledWaits() => ()
                | ~SettledStays() => ()
            ): void
            val () = buf_free(name)
        in
            all_settled(pf | dir, rest, found)
        end

(* ---- The walk ---- *)

(* The folder is read and closed before anything in it gets another name. *)
fun folder_settled{l:agez}(
    pf: !Ingress | dir: !Buf,
    opening: DirOpening(l),
    listing: ptr(l),
    folders: &AnyPaths >> _,
    found: &RecoveredNotes >> _
): void =
    case+ opening of
    | ~DirIsAbsent() => ()
    | ~DirNotOpened(e) => cut_told(e)
    | ~DirIsOpen() => let
            var beside: AnyPaths = PathsNil()
            val room = bufn_make(NAME_ROOM)
            val () = listing_read(DIR_ENTRIES_MAX, listing, dir, room, folders, beside)
            val () = bufn_free(room)
            val () = dir_close(listing)
        in
            all_settled(pf | dir, beside, found)
        end

(* The folders below the vault, each opened as itself: one that is a link by now is not entered. *)
fun folders_settled{b:nat} .<b>. (
    pf: !Ingress | budget: Budget(b),
    folders: &AnyPaths >> _,
    found: &RecoveredNotes >> _
): void =
    case+ folders of
    | PathsNil() => ()
    | ~PathsCons(dir, rest) => let
            val () = folders := rest
        in
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = buf_free(dir)
                in
                    cut_told(IngressTooLarge())
                end
            | BudgetLeft() => let
                    var listing: ptr?
                    val opening = open_dir_in(the_null_ptr, buf_cstr(dir), listing)
                    val () = folder_settled(pf | dir, opening, listing, folders, found)
                    val () = buf_free(dir)
                in
                    folders_settled(pf | budget_spend(budget), folders, found)
                end
        end

(* The path without the '/' it may end in: the notes' paths, which their unsaved copies are named after, are
   made from it. *)
fun without_slash(path: !Buf): Buf = let
    val clean = need_path_of(path)
    val size = buf_len(clean)
    val () =
        if size > 1 then (
            if buf_byte_is(clean, size - 1, 47) then
                buf_truncate(clean, size - 1)
            else
                ()
        ) else
            ()
    val () = buf_terminate(clean)
in
    clean
end

implement ingress_recover_notes(pf | vault) = let
    val root = without_slash(vault)
    var folders: AnyPaths = PathsNil()
    var found: RecoveredNotes = RecoveredNil()
    val () =
        if buf_len(root) > 0 then let
            var listing: ptr?
            val opening = open_dir(buf_cstr(root), listing)
            val () = folder_settled(pf | root, opening, listing, folders, found)
        in
            folders_settled(pf | budget_make(WALK_FOLDERS), folders, found)
        end else
            ()
    val () = paths_free(folders)
    val () = buf_free(root)
in
    found
end
