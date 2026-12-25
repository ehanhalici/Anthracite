#ifndef ANTHRACITE_FILES_CONTRACT_HATS
#define ANTHRACITE_FILES_CONTRACT_HATS

(* The contract of os/files.sats: what the comments of the face say, each sentence asked of the backend the
   runner is built over. Nothing here is a system's own: no path outside the root but those the face gives,
   no error number, no call. The root is a new, empty directory, but for the directory "links" when the
   runner could make symbolic links there:
     links/file ("target"), links/dir (with the file "inside"), links/to_file -> file, links/to_dir -> dir,
     links/to_none -> nothing;
   and but for the directory "closed" when it could make one that may not be opened. *)
#include "./contract_tools.hats"

(* ---- Whole files ------------------------------------------------------------------- *)

(* n bytes that go through all 256 values. *)
fun byte_run{n:nat} .<n>. (b: &Buf >> _, n: int(n), v: ByteValue): void =
    if n > 0 then let
        val () = buf_push(b, v)
        val next = (if v < 255 then v + 1 else 0): ByteValue
    in
        byte_run(b, n - 1, next)
    end

(* A file of n bytes is read back as it was written, and its size is told the same everywhere. *)
fun bytes_come_back(dir: string, n: Nat): bool = let
    val path = need_path_in(dir, "bytes")
    var b: Buf = buf_make(n + 1)
    val () = byte_run(b, n, 0)
    val written = is_done(write_file(buf_cstr(path), b))
    val size = file_size(buf_cstr(path))
    val stamp = path_stamp(buf_cstr(path))
    val r = text_file_read(buf_cstr(path))
    val () = buf_free(path)
    val same = (
        case+ r of
        | ~TextFileError(_) => false
        | ~TextFile(now) => let
                val same = buf_len(now) = n andalso buf_range_eq(now, 0, b, 0, n)
                val () = buf_free(now)
            in
                same
            end
    ): bool
    val () = buf_free(b)
in
    written andalso same andalso size = n andalso stamp.length = llint_of_any_int(n)
end

fun s_read_gives_what_was_written(dir: string): bool =
    bytes_come_back(dir, 0)
        andalso bytes_come_back(dir, 1)
        andalso bytes_come_back(dir, 4096)
        andalso bytes_come_back(dir, 70001)

(* How a read ended: with that many bytes, or why it has none. *)
datatype ReadAs =
    | ReadBytes
    | ReadOther
    | ReadMissing
    | ReadTooLarge
    | ReadIoFailed

fun read_as(r: TextFileResult, wanted: string): ReadAs =
    case+ r of
    | ~TextFile(b) => let
            val text = text_buf(wanted)
            val n = buf_len(text)
            val same = buf_len(b) = n andalso buf_range_eq(b, 0, text, 0, n)
            val () = buf_free(text)
            val () = buf_free(b)
        in
            if same then ReadBytes() else ReadOther()
        end
    | ~TextFileError(e) =>
        case+ e of
        | IngressMissing() => ReadMissing()
        | IngressTooLarge() => ReadTooLarge()
        | IngressIoFailed() => ReadIoFailed()
        | IngressBadUtf8() => ReadOther()
        | IngressOutOfRange() => ReadOther()
        | IngressMalformed() => ReadOther()

fun read_word(r: ReadAs): int =
    case+ r of
    | ReadBytes() => 0
    | ReadOther() => 1
    | ReadMissing() => 2
    | ReadTooLarge() => 3
    | ReadIoFailed() => 4

fun is_read(a: ReadAs, b: ReadAs): bool = read_word(a) = read_word(b)

fun read_limited{l:int}(dir: string, name: string, limit: int(l), wanted: string): ReadAs = let
    val path = need_path_in(dir, name)
    val r = read_as(text_file_read_max(buf_cstr(path), limit), wanted)
    val () = buf_free(path)
in
    r
end

fun read_head{k:int}(dir: string, name: string, count: int(k), wanted: string): ReadAs = let
    val path = need_path_in(dir, name)
    val r = read_as(text_file_read_head(buf_cstr(path), count), wanted)
    val () = buf_free(path)
in
    r
end

fun s_read_of_nothing_is_missing(dir: string): bool =
    is_read(read_limited(dir, "none", 100, ""), ReadMissing())
        andalso is_read(read_limited(dir, "none/none", 100, ""), ReadMissing())
        andalso is_read(read_head(dir, "none", 4, ""), ReadMissing())

fun s_read_over_the_limit_is_too_large(dir: string): bool =
    is_done(saved(dir, "ten", "0123456789"))
        andalso is_done(made_empty(dir, "empty"))
        andalso is_read(read_limited(dir, "ten", 10, "0123456789"), ReadBytes())
        andalso is_read(read_limited(dir, "ten", 9, ""), ReadTooLarge())
        andalso is_read(read_limited(dir, "ten", 0, ""), ReadTooLarge())
        andalso is_read(read_limited(dir, "empty", 0, ""), ReadBytes())
        andalso is_read(read_limited(dir, "empty", ~1, ""), ReadTooLarge())

(* A directory has no bytes to read: whatever the reason, it is no text. *)
fun s_read_of_a_directory_is_no_text(dir: string): bool = let
    fun refused(r: ReadAs): bool =
        case+ r of
        | ReadBytes() => false
        | ReadOther() => false
        | ReadMissing() => true
        | ReadTooLarge() => true
        | ReadIoFailed() => true
in
    is_done(made_dir(dir, "sub")) andalso refused(read_limited(dir, "sub", 2147483647, ""))
end

fun s_head_is_at_most_count_bytes(dir: string): bool =
    is_done(saved(dir, "ten", "0123456789"))
        andalso is_read(read_head(dir, "ten", 4, "0123"), ReadBytes())
        andalso is_read(read_head(dir, "ten", 10, "0123456789"), ReadBytes())
        andalso is_read(read_head(dir, "ten", 50, "0123456789"), ReadBytes())
        andalso is_read(read_head(dir, "ten", 0, ""), ReadBytes())
        andalso is_read(read_head(dir, "ten", ~3, ""), ReadBytes())

(* ---- Stamps and questions ------------------------------------------------------------ *)

fun s_stamp_of_nothing_is_zero(dir: string): bool = let
    val s = stamp_there(dir, "none")
in
    if s.exists then
        false
    else
        s.seconds = 0LL
            andalso s.nanoseconds = 0
            andalso s.length = 0LL
            andalso s.device = 0ULL
            andalso s.inode = 0ULL
end

fun is_same_file(a: PathStamp, b: PathStamp): bool = a.device = b.device andalso a.inode = b.inode

fun is_same_stamp(a: PathStamp, b: PathStamp): bool =
    a.exists = b.exists
        andalso a.seconds = b.seconds
        andalso a.nanoseconds = b.nanoseconds
        andalso a.length = b.length
        andalso is_same_file(a, b)

fun s_stamp_stays_until_a_save(dir: string): bool =
    if is_done(saved(dir, "a", "one")) then let
        val first = stamp_there(dir, "a")
        val again = stamp_there(dir, "a")
        val saved_again = is_done(saved(dir, "a", "two"))
        val after = stamp_there(dir, "a")
    in
        saved_again
            andalso first.exists
            andalso is_same_stamp(first, again)
            andalso not(is_same_stamp(first, after))
    end else
        false

fun s_two_files_have_two_identities(dir: string): bool =
    is_done(saved(dir, "a", "x"))
        andalso is_done(saved(dir, "b", "x"))
        andalso is_done(copied(dir, "a", "c"))
        andalso not(is_same_file(stamp_there(dir, "a"), stamp_there(dir, "b")))
        andalso not(is_same_file(stamp_there(dir, "a"), stamp_there(dir, "c")))

(* The program knows a file it wrote by its stamp after the file changed its name. *)
fun s_stamp_goes_with_the_file(dir: string): bool =
    if is_done(saved(dir, "a", "one")) andalso is_done(saved(dir, "b", "other")) then let
        val a = stamp_there(dir, "a")
        val b = stamp_there(dir, "b")
        val swapped = is_done(swapped(dir, "a", "b"))
        val a_now = stamp_there(dir, "a")
        val b_now = stamp_there(dir, "b")
        val renamed = is_done(renamed(dir, "a", "c"))
        val renamed_new = is_done(renamed_new(dir, "c", "d"))
        val d_now = stamp_there(dir, "d")
    in
        swapped
            andalso renamed
            andalso renamed_new
            andalso is_same_stamp(a, b_now)
            andalso is_same_stamp(b, a_now)
            andalso is_same_stamp(b, d_now)
    end else
        false

fun is_link_there(dir: string, name: string): bool = let
    val path = need_path_in(dir, name)
    val r = path_is_link(buf_cstr(path))
    val () = buf_free(path)
in
    r
end

fun s_questions_tell_what_is_there(dir: string): bool =
    is_done(saved(dir, "file", "four"))
        andalso is_done(made_dir(dir, "sub"))
        andalso is_there(dir, "file")
        andalso not(is_dir_there(dir, "file"))
        andalso not(is_link_there(dir, "file"))
        andalso size_there(dir, "file") = 4
        andalso is_there(dir, "sub")
        andalso is_dir_there(dir, "sub")
        andalso not(is_link_there(dir, "sub"))
        andalso is_nothing(dir, "none")
        andalso is_nothing(dir, "none/none")
        andalso is_nothing(dir, "file/none")
        andalso not(is_link_there(dir, "none"))

(* ---- Effects ------------------------------------------------------------------------ *)

fun s_write_replaces_the_whole_file(dir: string): bool =
    is_done(saved(dir, "a", "a long text that was here before"))
        andalso is_done(saved(dir, "a", "short"))
        andalso holds_text(dir, "a", "short")
        andalso is_done(made_empty(dir, "a"))
        andalso size_there(dir, "a") = 0

(* A write goes through no file that stays. *)
fun s_write_leaves_no_other_file(dir: string): bool =
    is_done(saved(dir, "a", "one"))
        andalso is_done(saved(dir, "a", "two"))
        andalso is_done(made_empty(dir, "b"))
        andalso has_entries(dir, ".", 2)

fun s_failed_write_changes_nothing(dir: string): bool =
    is_failed(saved(dir, "none/a", "x"))
        andalso is_nothing(dir, "none")
        andalso is_done(made_dir(dir, "sub"))
        andalso is_done(saved(dir, "sub/kept", "kept"))
        andalso is_failed(saved(dir, "sub", "x"))
        andalso is_failed(made_empty(dir, "sub"))
        andalso holds_text(dir, "sub/kept", "kept")
        andalso has_entries(dir, "sub", 1)
        andalso has_entries(dir, ".", 1)

fun counted(dir: string, name: string, b: !Buf, n: Nat): int = let
    val path = need_path_in(dir, name)
    val r = fs_write_buf(buf_cstr(path), b, n)
    val () = buf_free(path)
in
    r
end

(* 1 when the n bytes reached the path: a buffer that has no n bytes cannot give them. *)
fun s_counted_write_is_whole_or_none(dir: string): bool = let
    val b = text_buf("0123456789")
    val part = counted(dir, "a", b, 4)
    val is_part = holds_text(dir, "a", "0123")
    val all = counted(dir, "a", b, 10)
    val is_all = holds_text(dir, "a", "0123456789")
    val none = counted(dir, "a", b, 1000000)
    val is_kept = holds_text(dir, "a", "0123456789")
    val empty = counted(dir, "a", b, 0)
    val is_empty = size_there(dir, "a") = 0
    val () = buf_free(b)
in
    part = 1
        andalso is_part
        andalso all = 1
        andalso is_all
        andalso none = 0
        andalso is_kept
        andalso empty = 1
        andalso is_empty
        andalso has_entries(dir, ".", 1)
end

fun s_make_dir_wants_a_free_name(dir: string): bool =
    is_done(made_dir(dir, "sub"))
        andalso is_dir_there(dir, "sub")
        andalso has_entries(dir, "sub", 0)
        andalso is_done(saved(dir, "file", "x"))
        andalso is_failed(made_dir(dir, "sub"))
        andalso is_failed(made_dir(dir, "file"))
        andalso is_failed(made_dir(dir, "none/sub"))
        andalso is_nothing(dir, "none")
        andalso holds_text(dir, "file", "x")

fun s_rename_moves_a_file(dir: string): bool =
    is_done(made_dir(dir, "sub"))
        andalso is_done(saved(dir, "a", "one"))
        andalso is_done(renamed(dir, "a", "sub/b"))
        andalso is_nothing(dir, "a")
        andalso holds_text(dir, "sub/b", "one")
        andalso is_done(saved(dir, "c", "two"))
        andalso is_done(renamed(dir, "c", "sub/b"))
        andalso is_nothing(dir, "c")
        andalso holds_text(dir, "sub/b", "two")
        andalso has_entries(dir, "sub", 1)

fun s_failed_rename_changes_nothing(dir: string): bool =
    is_done(saved(dir, "a", "one"))
        andalso is_failed(renamed(dir, "none", "a"))
        andalso is_failed(renamed(dir, "a", "none/a"))
        andalso holds_text(dir, "a", "one")
        andalso has_entries(dir, ".", 1)

(* A file does not take the name of a directory, empty or not, nor a directory that of a file. *)
fun s_rename_keeps_files_and_directories_apart(dir: string): bool =
    is_done(saved(dir, "a", "one"))
        andalso is_done(made_dir(dir, "empty"))
        andalso is_done(made_dir(dir, "full"))
        andalso is_done(saved(dir, "full/b", "two"))
        andalso is_failed(renamed(dir, "a", "empty"))
        andalso is_failed(renamed(dir, "a", "full"))
        andalso is_failed(renamed(dir, "full", "a"))
        andalso is_failed(renamed(dir, "full", "full/inside"))
        andalso holds_text(dir, "a", "one")
        andalso holds_text(dir, "full/b", "two")
        andalso has_entries(dir, "empty", 0)
        andalso has_entries(dir, ".", 3)

fun s_rename_moves_a_directory_with_its_tree(dir: string): bool =
    is_done(made_dir(dir, "d"))
        andalso is_done(made_dir(dir, "d/e"))
        andalso is_done(saved(dir, "d/e/f", "deep"))
        andalso is_done(renamed(dir, "d", "g"))
        andalso is_nothing(dir, "d")
        andalso holds_text(dir, "g/e/f", "deep")
        andalso is_failed(renamed(dir, "g", "g/e/g"))
        andalso holds_text(dir, "g/e/f", "deep")

fun s_swap_changes_places(dir: string): bool =
    is_done(made_dir(dir, "sub"))
        andalso is_done(saved(dir, "a", "one"))
        andalso is_done(saved(dir, "sub/b", "two"))
        andalso is_done(swapped(dir, "a", "sub/b"))
        andalso holds_text(dir, "a", "two")
        andalso holds_text(dir, "sub/b", "one")
        andalso has_entries(dir, ".", 2)
        andalso has_entries(dir, "sub", 1)

fun s_swap_wants_both(dir: string): bool =
    is_done(saved(dir, "a", "one"))
        andalso is_failed(swapped(dir, "a", "none"))
        andalso is_failed(swapped(dir, "none", "a"))
        andalso is_failed(swapped(dir, "none", "neither"))
        andalso holds_text(dir, "a", "one")
        andalso has_entries(dir, ".", 1)

(* What another program wrote after this one had looked is at hand after the swap, not lost. *)
fun s_swap_hands_over_what_was_there(dir: string): bool =
    is_done(saved(dir, "note", "read"))
        andalso is_done(saved(dir, "staged", "mine"))
        andalso is_done(saved(dir, "note", "theirs"))
        andalso is_done(swapped(dir, "note", "staged"))
        andalso holds_text(dir, "note", "mine")
        andalso holds_text(dir, "staged", "theirs")

fun s_rename_new_wants_a_free_name(dir: string): bool =
    is_done(saved(dir, "a", "one"))
        andalso is_done(saved(dir, "b", "two"))
        andalso is_done(made_dir(dir, "sub"))
        andalso is_failed(renamed_new(dir, "a", "b"))
        andalso is_failed(renamed_new(dir, "a", "sub"))
        andalso is_failed(renamed_new(dir, "none", "c"))
        andalso holds_text(dir, "a", "one")
        andalso holds_text(dir, "b", "two")
        andalso has_entries(dir, "sub", 0)
        andalso has_entries(dir, ".", 3)
        andalso is_done(renamed_new(dir, "a", "c"))
        andalso is_nothing(dir, "a")
        andalso holds_text(dir, "c", "one")

fun s_unlink_removes_a_file_alone(dir: string): bool =
    is_done(saved(dir, "a", "one"))
        andalso is_done(made_dir(dir, "sub"))
        andalso is_done(unlinked(dir, "a"))
        andalso is_nothing(dir, "a")
        andalso is_failed(unlinked(dir, "a"))
        andalso is_failed(unlinked(dir, "sub"))
        andalso is_dir_there(dir, "sub")

fun s_remove_dir_removes_an_empty_one_alone(dir: string): bool =
    is_done(made_dir(dir, "sub"))
        andalso is_done(saved(dir, "sub/a", "one"))
        andalso is_done(saved(dir, "file", "x"))
        andalso is_failed(removed_dir(dir, "sub"))
        andalso holds_text(dir, "sub/a", "one")
        andalso is_failed(removed_dir(dir, "file"))
        andalso holds_text(dir, "file", "x")
        andalso is_failed(removed_dir(dir, "none"))
        andalso is_done(unlinked(dir, "sub/a"))
        andalso is_done(removed_dir(dir, "sub"))
        andalso is_nothing(dir, "sub")

fun s_copy_makes_a_second_file(dir: string): bool =
    is_done(saved(dir, "a", "one"))
        andalso is_done(copied(dir, "a", "b"))
        andalso is_done(saved(dir, "a", "changed"))
        andalso holds_text(dir, "b", "one")
        andalso is_failed(copied(dir, "a", "b"))
        andalso holds_text(dir, "b", "one")
        andalso holds_text(dir, "a", "changed")

fun s_failed_copy_leaves_nothing(dir: string): bool =
    is_done(made_dir(dir, "sub"))
        andalso is_done(saved(dir, "a", "one"))
        andalso is_failed(copied(dir, "none", "b"))
        andalso is_failed(copied(dir, "sub", "b"))
        andalso is_nothing(dir, "b")
        andalso is_failed(copied(dir, "a", "none/b"))
        andalso has_entries(dir, ".", 2)

(* ---- File times ---------------------------------------------------------------------- *)

macdef UNTOUCHED_SECONDS = 123456789LL
macdef UNTOUCHED_NANOSECONDS = 987

fun birth_there(dir: string, name: string): @(bool, llint, SubSecond) = let
    val path = need_path_in(dir, name)
    var seconds: llint = UNTOUCHED_SECONDS
    var nanoseconds: SubSecond = UNTOUCHED_NANOSECONDS
    val known = birth_time(buf_cstr(path), seconds, nanoseconds)
    val () = buf_free(path)
in
    @(known, seconds, nanoseconds)
end

fun is_untouched(seconds: llint, nanoseconds: SubSecond): bool =
    seconds = UNTOUCHED_SECONDS andalso nanoseconds = UNTOUCHED_NANOSECONDS

(* A file system may keep no creation times; nothing is written then. *)
fun s_unknown_birth_writes_nothing(dir: string): bool = let
    val none = birth_there(dir, "none")
    val made = is_done(saved(dir, "a", "x"))
    val some = birth_there(dir, "a")
    val again = birth_there(dir, "a")
    val is_same = some.0 = again.0 andalso some.1 = again.1 andalso some.2 = again.2
in
    made
        andalso not(none.0)
        andalso is_untouched(none.1, none.2)
        andalso is_same
        andalso (
            if some.0 then
                true
            else
                is_untouched(some.1, some.2)
        )
end

datatype KeptAs =
    (* this very time *)
    | KeptThat
    | KeptOther
    (* nothing kept, and nothing written *)
    | KeptNone
    | KeptWrong

fun kept_there(dir: string, name: string, seconds: llint, nanoseconds: SubSecond): KeptAs = let
    val path = need_path_in(dir, name)
    var s: llint = UNTOUCHED_SECONDS
    var ns: SubSecond = UNTOUCHED_NANOSECONDS
    val kept = kept_birth_time(buf_cstr(path), s, ns)
    val () = buf_free(path)
in
    case+ kept of
    | BirthKept() =>
        if s = seconds andalso ns = nanoseconds then
            KeptThat()
        else
            KeptOther()
    | BirthNotKept() =>
        if is_untouched(s, ns) then
            KeptNone()
        else
            KeptWrong()
    | BirthNoTimeRecord() => KeptWrong()
end

fun is_kept_none(k: KeptAs): bool =
    case+ k of
    | KeptNone() => true
    | KeptThat() => false
    | KeptOther() => false
    | KeptWrong() => false

fun is_kept_that(k: KeptAs): bool =
    case+ k of
    | KeptThat() => true
    | KeptNone() => false
    | KeptOther() => false
    | KeptWrong() => false

fun kept_now(dir: string, name: string, seconds: llint, nanoseconds: SubSecond): Effected = let
    val path = need_path_in(dir, name)
    val r = keep_birth_time(buf_cstr(path), seconds, nanoseconds)
    val () = buf_free(path)
in
    r
end

(* The edges of a time: before 1970, the last nanosecond, the start. *)
fun s_kept_time_is_read_back(dir: string): bool =
    is_done(saved(dir, "a", "x"))
        andalso is_kept_none(kept_there(dir, "a", 0LL, 0))
        andalso is_done(kept_now(dir, "a", ~86401LL, 999999999))
        andalso is_kept_that(kept_there(dir, "a", ~86401LL, 999999999))
        andalso is_done(kept_now(dir, "a", 0LL, 0))
        andalso is_kept_that(kept_there(dir, "a", 0LL, 0))
        andalso is_done(kept_now(dir, "a", 1766540000LL, 1))
        andalso is_kept_that(kept_there(dir, "a", 1766540000LL, 1))
        andalso holds_text(dir, "a", "x")

fun s_kept_time_wants_a_file(dir: string): bool =
    is_failed(kept_now(dir, "none", 5LL, 5))
        andalso is_kept_none(kept_there(dir, "none", 5LL, 5))
        andalso is_nothing(dir, "none")

(* It is the file's, not the name's. *)
fun s_kept_time_goes_with_the_file(dir: string): bool =
    is_done(saved(dir, "a", "one"))
        andalso is_done(saved(dir, "b", "two"))
        andalso is_done(kept_now(dir, "a", 77LL, 7))
        andalso is_done(swapped(dir, "a", "b"))
        andalso is_kept_that(kept_there(dir, "b", 77LL, 7))
        andalso is_kept_none(kept_there(dir, "a", 0LL, 0))
        andalso is_done(renamed(dir, "b", "c"))
        andalso is_done(renamed_new(dir, "c", "d"))
        andalso is_kept_that(kept_there(dir, "d", 77LL, 7))

(* ---- Directories ----------------------------------------------------------------------- *)

datatype OpenedAs =
    | OpenedIt
    | OpenedAbsent
    | OpenedNot

fun is_absent(o: OpenedAs): bool =
    case+ o of
    | OpenedAbsent() => true
    | OpenedIt() => false
    | OpenedNot() => false

fun opened_as{l:addr}(o: DirOpening(l), d: ptr(l)): OpenedAs =
    case+ o of
    | ~DirIsOpen() => let
            val () = dir_close(d)
        in
            OpenedIt()
        end
    | ~DirIsAbsent() => OpenedAbsent()
    | ~DirNotOpened(_) => OpenedNot()

fun opening_there(dir: string, name: string): OpenedAs = let
    val path = need_path_in(dir, name)
    var d: ptr?
    val o = open_dir(buf_cstr(path), d)
    val () = buf_free(path)
in
    opened_as(o, d)
end

fun s_open_dir_tells_of_no_directory(dir: string): bool =
    is_done(saved(dir, "file", "x"))
        andalso is_absent(opening_there(dir, "none"))
        andalso is_absent(opening_there(dir, "none/none"))
        andalso is_absent(opening_there(dir, "file"))

(* n times the byte v, terminated. *)
fun byte_filled{n:nat} .<n>. (b: &Buf >> _, n: int(n), v: ByteValue): void =
    if n > 0 then let
        val () = buf_push(b, v)
    in
        byte_filled(b, n - 1, v)
    end else
        buf_terminate(b)

fun name_of{n:nat}(n: int(n), v: ByteValue): Buf = let
    var b: Buf = buf_make(n + 1)
    val () = byte_filled(b, n, v)
in
    b
end

(* "a", "aa", "aaa", ...: n files, and as many directories "b", "bb", ... *)
fun many_made{n:nat} .<n>. (dir: string, n: int(n)): bool =
    if n = 0 then
        true
    else let
        val file = name_of(n, 97)
        val sub = name_of(n, 98)
        val made =
            is_done(made_empty(dir, buf_cstr(file))) andalso is_done(made_dir(dir, buf_cstr(sub)))
        val () = buf_free(file)
        val () = buf_free(sub)
    in
        if made then many_made(dir, n - 1) else false
    end

fun many_listed{n:nat} .<n>. (dir: string, n: int(n)): bool =
    if n = 0 then
        true
    else let
        val file = name_of(n, 97)
        val sub = name_of(n, 98)
        val listed =
            is_listed_file(listing_at(dir, buf_cstr(file)))
                andalso is_listed_dir(listing_at(dir, buf_cstr(sub)))
        val () = buf_free(file)
        val () = buf_free(sub)
    in
        if listed then many_listed(dir, n - 1) else false
    end

fun s_listing_tells_every_entry_once(dir: string): bool =
    many_made(dir, 60) andalso many_listed(dir, 60) andalso has_entries(dir, ".", 120)

fun s_empty_directory_lists_nothing(dir: string): bool =
    has_entries(dir, ".", 0)
        andalso is_done(made_dir(dir, "sub"))
        andalso has_entries(dir, "sub", 0)
        andalso is_done(saved(dir, "sub/a", "x"))
        andalso is_done(unlinked(dir, "sub/a"))
        andalso has_entries(dir, "sub", 0)

(* A name that is written, found by its path, listed byte for byte, renamed and removed. *)
fun name_goes_round(dir: string, name: string): bool =
    is_done(saved(dir, name, name))
        andalso holds_text(dir, name, name)
        andalso is_listed_file(listing_at(dir, name))
        andalso is_done(renamed(dir, name, "plain"))
        andalso is_done(renamed_new(dir, "plain", name))
        andalso is_listed_file(listing_at(dir, name))
        andalso is_done(unlinked(dir, name))
        andalso is_done(made_dir(dir, name))
        andalso is_listed_dir(listing_at(dir, name))
        andalso is_done(removed_dir(dir, name))
        andalso has_entries(dir, ".", 0)

(* Composed and decomposed letters are other bytes, so other names. *)
fun s_names_are_bytes_of_utf8(dir: string): bool =
    name_goes_round(dir, "Günlük İğdır şöyle ıçık.md")
        andalso name_goes_round(dir, "ملاحظات اليوم.md")
        andalso name_goes_round(dir, "كِتَابٌ ۝ ۱۲۳")
        andalso name_goes_round(dir, "日本語 \360\237\223\235.md")
        andalso name_goes_round(dir, "a b  c")
        andalso name_goes_round(dir, "100%s %n.md")
        andalso is_done(saved(dir, "\303\274", "composed"))
        andalso is_done(saved(dir, "u\314\210", "decomposed"))
        andalso holds_text(dir, "\303\274", "composed")
        andalso has_entries(dir, ".", 2)

fun s_dots_in_names_are_plain(dir: string): bool =
    name_goes_round(dir, ".hidden")
        andalso name_goes_round(dir, "..two")
        andalso name_goes_round(dir, "...")
        andalso name_goes_round(dir, "a.b.c")
        andalso name_goes_round(dir, "note.tmp")

(* 255 bytes, the longest name there is (DIR_NAME_BYTES), of a directory and of a file renamed to it. *)
fun s_longest_name_is_listed_whole(dir: string): bool = let
    val name = name_of(255, 110)
    val long = buf_cstr(name)
    val r =
        is_done(made_dir(dir, long))
            andalso is_listed_dir(listing_at(dir, long))
            andalso is_done(removed_dir(dir, long))
            andalso is_done(saved(dir, "a", "x"))
            andalso is_done(renamed(dir, "a", long))
            andalso holds_text(dir, long, "x")
            andalso is_listed_file(listing_at(dir, long))
            andalso is_done(unlinked(dir, long))
    val () = buf_free(name)
in
    r
end

(* 127 letters of two bytes, and one more. *)
fun s_longest_name_in_letters(dir: string): bool = let
    var name: Buf = buf_make(256)

    fun letters{n:nat} .<n>. (b: &Buf >> _, n: int(n)): void =
        if n > 0 then let
            val () = buf_push_cstr(b, "ş")
        in
            letters(b, n - 1)
        end

    val () = letters(name, 127)
    val () = buf_push_cstr(name, "x")
    val () = buf_terminate(name)
    val long = buf_cstr(name)
    val r =
        is_done(made_dir(dir, long))
            andalso is_listed_dir(listing_at(dir, long))
            andalso is_done(removed_dir(dir, long))
    val () = buf_free(name)
in
    r
end

(* A file whose name is there can be saved: whatever the backend writes on the way must have a name too. *)
fun s_file_of_the_longest_name_is_saved(dir: string): bool = let
    val name = name_of(255, 110)
    val long = buf_cstr(name)
    val r =
        is_done(saved(dir, "a", "x"))
            andalso is_done(renamed(dir, "a", long))
            andalso is_done(saved(dir, long, "y"))
            andalso holds_text(dir, long, "y")
            andalso has_entries(dir, ".", 1)
    val () = buf_free(name)
in
    r
end

fun s_longer_name_is_refused(dir: string): bool = let
    val name = name_of(256, 110)
    val long = buf_cstr(name)
    val r =
        is_done(saved(dir, "a", "x"))
            andalso is_failed(made_dir(dir, long))
            andalso is_failed(saved(dir, long, "x"))
            andalso is_failed(renamed(dir, "a", long))
            andalso is_failed(renamed_new(dir, "a", long))
            andalso is_failed(copied(dir, "a", long))
            andalso is_nothing(dir, long)
            andalso holds_text(dir, "a", "x")
            andalso has_entries(dir, ".", 1)
    val () = buf_free(name)
in
    r
end

(* n more directories below path, one in the other; the innermost is at path afterwards. *)
fun deep_made{n:nat} .<n>. (path: &Buf >> _, n: int(n)): bool =
    if n = 0 then
        true
    else let
        val () = buf_push_cstr(path, "/aşağı")
        val () = buf_terminate(path)
    in
        if is_done(make_dir(buf_cstr(path))) then
            deep_made(path, n - 1)
        else
            false
    end

(* The path without its last part. *)
fun path_shortened(path: &Buf >> _): void = let
    val size = buf_len(path)
    val cut = buf_rfind_byte(path, 0, size, 47)
    val () = (if cut >= 0 then buf_truncate(path, cut) else ()): void
in
    buf_terminate(path)
end

fun deep_removed{n:nat} .<n>. (path: &Buf >> _, n: int(n)): bool =
    if n = 0 then
        true
    else if is_done(remove_dir(buf_cstr(path))) then let
        val () = path_shortened(path)
    in
        deep_removed(path, n - 1)
    end else
        false

macdef DEEP_LEVELS = 60

fun s_deep_tree_is_a_tree(dir: string): bool = let
    var path: Buf = need_path(dir)
    val made = deep_made(path, DEEP_LEVELS)
    val deep = need_path_of(path)
    val used =
        made
            andalso is_done(saved(buf_cstr(deep), "not.md", "deep"))
            andalso holds_text(buf_cstr(deep), "not.md", "deep")
            andalso is_listed_file(listing_at(buf_cstr(deep), "not.md"))
            andalso is_failed(remove_dir(buf_cstr(deep)))
            andalso is_done(unlinked(buf_cstr(deep), "not.md"))
    val () = buf_free(deep)
    val removed = (
        if used then
            deep_removed(path, DEEP_LEVELS)
        else
            false
    ): bool
    val () = buf_free(path)
in
    removed andalso has_entries(dir, ".", 0)
end

(* ---- Entries of an open directory --------------------------------------------------------- *)

(* The directory name of dir is open while f runs. *)
fun while_open(dir: string, name: string, f: (string, ptr) -> bool): bool = let
    val path = need_path_in(dir, name)
    var d: ptr?
    val opening = open_dir(buf_cstr(path), d)
    val () = buf_free(path)
in
    case+ opening of
    | ~DirIsOpen() => let
            val r = f(dir, d)
            val () = dir_close(d)
        in
            r
        end
    | ~DirIsAbsent() => false
    | ~DirNotOpened(_) => false
end

fun opening_in(d: ptr, name: string): OpenedAs = let
    var inner: ptr?
    val o = open_dir_in(d, name, inner)
in
    opened_as(o, inner)
end

fun is_opened(o: OpenedAs): bool =
    case+ o of
    | OpenedIt() => true
    | OpenedAbsent() => false
    | OpenedNot() => false

(* The entries of the directory name of the open one. *)
fun entries_in(d: ptr, name: string, wanted: string): Listing = let
    var inner: ptr?
in
    case+ open_dir_in(d, name, inner) of
    | ~DirIsOpen() => let
            val l =
                listing_read(LISTING_MAX, inner, "", wanted, @{entries = 0, wanted = ListedNot()})
            val () = dir_close(inner)
        in
            l
        end
    | ~DirIsAbsent() => @{entries = 0, wanted = ListedWrong()}
    | ~DirNotOpened(_) => @{entries = 0, wanted = ListedWrong()}
end

fun s_directory_opens_in_an_open_one(dir: string): bool = let
    fun inside(dir: string, d: ptr): bool =
        is_opened(opening_in(d, "e"))
            andalso is_listed_file(entries_in(d, "e", "f"))
            andalso not(is_opened(opening_in(d, "file")))
in
    is_done(made_dir(dir, "d"))
        andalso is_done(made_dir(dir, "d/e"))
        andalso is_done(saved(dir, "d/e/f", "x"))
        andalso is_done(saved(dir, "d/file", "x"))
        andalso while_open(dir, "d", inside)
end

(* DirIsAbsent is "no directory at the path": a name nothing is under is told so here as well. *)
fun s_open_directory_tells_of_no_entry(dir: string): bool = let
    fun inside(dir: string, d: ptr): bool = is_absent(opening_in(d, "none"))
in
    is_done(made_dir(dir, "d")) andalso while_open(dir, "d", inside)
end

(* Without an open directory the name is a path of its own. *)
fun s_no_directory_means_a_path(dir: string): bool = let
    val sub = need_path_in(dir, "d")
    val file = need_path_in(dir, "d/file")
    val r =
        is_done(made_dir(dir, "d"))
            andalso is_done(saved(dir, "d/file", "x"))
            andalso is_opened(opening_in(the_null_ptr, buf_cstr(sub)))
            andalso is_failed(remove_dir_in(the_null_ptr, buf_cstr(sub)))
            andalso is_done(unlink_in(the_null_ptr, buf_cstr(file)))
            andalso is_done(remove_dir_in(the_null_ptr, buf_cstr(sub)))
            andalso is_nothing(dir, "d")
    val () = buf_free(sub)
    val () = buf_free(file)
in
    r
end

fun s_removals_in_an_open_directory(dir: string): bool = let
    fun inside(dir: string, d: ptr): bool =
        is_failed(unlink_in(d, "sub"))
            andalso is_failed(remove_dir_in(d, "file"))
            andalso is_failed(remove_dir_in(d, "sub"))
            andalso is_failed(unlink_in(d, "none"))
            andalso is_failed(remove_dir_in(d, "none"))
            andalso holds_text(dir, "d/file", "x")
            andalso holds_text(dir, "d/sub/a", "y")
            andalso is_done(unlinked(dir, "d/sub/a"))
            andalso is_done(remove_dir_in(d, "sub"))
            andalso is_done(unlink_in(d, "file"))
            andalso has_entries(dir, "d", 0)
in
    is_done(made_dir(dir, "d"))
        andalso is_done(made_dir(dir, "d/sub"))
        andalso is_done(saved(dir, "d/file", "x"))
        andalso is_done(saved(dir, "d/sub/a", "y"))
        andalso while_open(dir, "d", inside)
end

(* The open directory changes its name and another takes the old one: the one that was opened is meant. *)
fun s_open_directory_is_meant_whatever_its_path(dir: string): bool = let
    fun inside(dir: string, d: ptr): bool =
        is_done(renamed(dir, "d", "moved"))
            andalso is_done(made_dir(dir, "d"))
            andalso is_done(made_dir(dir, "d/sub"))
            andalso is_done(saved(dir, "d/file", "other"))
            andalso is_done(unlink_in(d, "file"))
            andalso is_done(remove_dir_in(d, "sub"))
            andalso holds_text(dir, "d/file", "other")
            andalso is_dir_there(dir, "d/sub")
            andalso has_entries(dir, "moved", 0)
in
    is_done(made_dir(dir, "d"))
        andalso is_done(made_dir(dir, "d/sub"))
        andalso is_done(saved(dir, "d/file", "x"))
        andalso while_open(dir, "d", inside)
end

(* ---- Symbolic links ------------------------------------------------------------------------- *)

fun s_questions_follow_a_link(links: string): bool =
    is_link_there(links, "to_file")
        andalso is_link_there(links, "to_dir")
        andalso is_link_there(links, "to_none")
        andalso not(is_link_there(links, "file"))
        andalso is_there(links, "to_file")
        andalso is_dir_there(links, "to_dir")
        andalso not(is_dir_there(links, "to_file"))
        andalso not(is_there(links, "to_none"))
        andalso holds_text(links, "to_file", "target")
        andalso holds_text(links, "to_dir/inside", "inside")
        andalso is_same_file(stamp_there(links, "file"), stamp_there(links, "to_file"))
        andalso has_entries(links, "to_dir", 1)

fun s_link_is_no_file_to_copy(links: string): bool =
    is_failed(copied(links, "to_file", "copy")) andalso is_nothing(links, "copy")

(* The last of the three: it removes the links. *)
fun s_link_in_an_open_directory_is_itself_meant(links: string): bool = let
    fun inside(links: string, d: ptr): bool =
        not(is_opened(opening_in(d, "to_dir")))
            andalso is_failed(remove_dir_in(d, "to_dir"))
            andalso is_done(unlink_in(d, "to_dir"))
            andalso is_done(unlink_in(d, "to_none"))
            andalso is_done(unlink_in(d, "to_file"))
            andalso holds_text(links, "dir/inside", "inside")
            andalso holds_text(links, "file", "target")
            andalso has_entries(links, ".", 2)
in
    while_open(links, ".", inside)
end

(* ---- The unsaved copies and other directories ------------------------------------------------ *)

(* Whether the C strings of the two are the same; both are let go. *)
fun is_same_c_string(a: Buf, b: Buf): bool = let
    val same = cstr_same(buf_cstr(a), buf_cstr(b))
    val () = buf_free(a)
    val () = buf_free(b)
in
    same
end

fun is_empty_c_string(a: Buf): bool = is_same_c_string(a, text_buf(""))

fun s_copy_name_is_of_its_path(dir: string): bool = let
    val name = vfs_name_of("/kasa/not.md")
    val unset = buf_len(name) = 0
    val named = not(cstr_is_empty(buf_cstr(name)))
    val () = buf_free(name)
in
    unset
        andalso named
        andalso is_same_c_string(vfs_name_of("/kasa/not.md"), vfs_name_of("/kasa/not.md"))
        andalso is_same_c_string(vfs_name_of("/kasa/not.md"), vfs_path_of("/kasa/not.md"))
        andalso not(is_same_c_string(vfs_name_of("/kasa/not.md"), vfs_name_of("/başka/not.md")))
        andalso not(is_same_c_string(vfs_name_of("/kasa/not.md"), vfs_name_of("/kasa/not2.md")))
        andalso is_empty_c_string(vfs_name_of(""))
        andalso is_empty_c_string(vfs_path_of(""))
end

(* Asking for the path of a copy makes the folder it goes to, and no copy. *)
fun s_copy_path_has_its_folder(dir: string): bool = let
    var path: Buf = vfs_path_of("/anthracite-files-contract/no such note.md")
    val () = buf_trim_nul(path)
    val is_none = not(path_exists(buf_cstr(path)))
    val () = path_shortened(path)
    val is_dir = path_is_dir(buf_cstr(path))
    val () = buf_free(path)
in
    is_none andalso is_dir
end

(* The note's name is k letters, n times "ş" and ".md": its unsaved copy and the base of that can be written. *)
fun copies_are_written(k: Nat, n: Nat): bool = let
    fun letters{n:nat} .<n>. (b: &Buf >> _, n: int(n)): void =
        if n > 0 then let
            val () = buf_push_cstr(b, "ş")
        in
            letters(b, n - 1)
        end else
            ()

    var note: Buf = buf_make(320)
    val () = buf_push_cstr(note, "/anthracite-files-contract/")
    val () = byte_run(note, k, 97)
    val () = letters(note, n)
    val () = buf_push_cstr(note, ".md")
    val () = buf_terminate(note)
    var copy: Buf = vfs_path_of(buf_cstr(note))
    val () = buf_free(note)
    val () = buf_trim_nul(copy)
    val text = text_buf("text")
    val whole = is_done(write_file(buf_cstr(copy), text))
    val whole_gone = is_done(unlink_file(buf_cstr(copy)))
    val () = buf_push_cstr(copy, ".base")
    val () = buf_terminate(copy)
    val base = is_done(write_file(buf_cstr(copy), text))
    val base_gone = is_done(unlink_file(buf_cstr(copy)))
    val () = buf_free(text)
    val () = buf_free(copy)
in
    whole andalso whole_gone andalso base andalso base_gone
end

(* Names of 255 bytes, the most there are, and of 254: a cut at some byte is inside a character of one of them. *)
fun s_longest_name_has_a_copy(dir: string): bool =
    copies_are_written(0, 126) andalso copies_are_written(1, 125)

(* A room too small for the path has no path in it. *)
fun s_working_directory_is_a_directory(dir: string): bool = let
    val room = bufn_make(8192)
    val given = working_directory(room, 8191)
    val refused = not(working_directory(room, 1))
    val again = working_directory(room, 8191)
    val b = buf_index_close(room)
    val () = buf_trim_nul(b)
    val is_dir = path_is_dir(buf_cstr(b))
    val () = buf_free(b)
in
    given andalso refused andalso again andalso is_dir
end

(* Either a new, empty directory whose path is in the buffer, or none and an empty path. *)
fun temp_dir_there(b: !Buf): bool =
    case+ make_temp_dir(b) of
    | ~EffectDone() => path_is_dir(buf_cstr(b)) andalso has_entries(buf_cstr(b), ".", 0)
    | ~EffectFailed(_) => cstr_is_empty(buf_cstr(b))

fun s_temp_dir_is_new_or_none(dir: string): bool = let
    val a = buf_make(256)
    val b = buf_make(256)
    val a_there = temp_dir_there(a)
    val b_there = temp_dir_there(b)
    val is_none = cstr_is_empty(buf_cstr(a)) andalso cstr_is_empty(buf_cstr(b))
    val is_new = not(cstr_same(buf_cstr(a), buf_cstr(b)))
    val a_gone = (
        if is_none then
            true
        else
            is_done(remove_dir(buf_cstr(a)))
    ): bool
    val b_gone = (
        if is_none then
            true
        else
            is_done(remove_dir(buf_cstr(b)))
    ): bool
    val () = buf_free(a)
    val () = buf_free(b)
in
    a_there andalso b_there andalso (is_none orelse is_new) andalso a_gone andalso b_gone
end

(* ---- The contract ----------------------------------------------------------------------------- *)

(* The sentence f, asked in a new directory of its own. *)
fun asked(root: string, name: string, f: string -> bool, errors: &Nat >> _): void = let
    val dir = need_path_in(root, name)
    val holds = is_done(make_dir(buf_cstr(dir))) andalso f(buf_cstr(dir))
    val () = buf_free(dir)
in
    sentence(name, holds, errors)
end

(* A directory that is there and may not be opened is never read as absent. *)
fun is_closed(root: string, name: string): bool = let
    val path = need_path_in(root, name)
    var d: ptr?
    val o = open_dir(buf_cstr(path), d)
    val as_closed = (
        case+ opened_as(o, d) of
        | OpenedNot() => true
        | OpenedIt() => false
        | OpenedAbsent() => false
    ): bool
    val () = buf_free(path)
in
    as_closed
end

fun closed_contract(root: string, errors: &Nat >> _): void =
    if is_dir_there(root, "closed") then
        sentence("closed_directory_is_not_absent", is_closed(root, "closed"), errors)
    else
        println!("sentence=closed_directory_is_not_absent status=not_asked")

fun links_contract(root: string, errors: &Nat >> _): void =
    if is_dir_there(root, "links") then let
        val links = need_path_in(root, "links")
        val dir = buf_cstr(links)
        val () = sentence("questions_follow_a_link", s_questions_follow_a_link(dir), errors)
        val () = sentence("link_is_no_file_to_copy", s_link_is_no_file_to_copy(dir), errors)
        val () = sentence(
            "link_in_an_open_directory_is_itself_meant",
            s_link_in_an_open_directory_is_itself_meant(dir),
            errors
        )
    in
        buf_free(links)
    end else
        println!("sentence=links status=not_asked")

fun files_contract(root: string, errors: &Nat >> _): void = let
    val () = links_contract(root, errors)
    val () = closed_contract(root, errors)
    val () = asked(root, "read_gives_what_was_written", s_read_gives_what_was_written, errors)
    val () = asked(root, "read_of_nothing_is_missing", s_read_of_nothing_is_missing, errors)
    val () =
        asked(root, "read_over_the_limit_is_too_large", s_read_over_the_limit_is_too_large, errors)
    val () = asked(root, "read_of_a_directory_is_no_text", s_read_of_a_directory_is_no_text, errors)
    val () = asked(root, "head_is_at_most_count_bytes", s_head_is_at_most_count_bytes, errors)
    val () = asked(root, "stamp_of_nothing_is_zero", s_stamp_of_nothing_is_zero, errors)
    val () = asked(root, "stamp_stays_until_a_save", s_stamp_stays_until_a_save, errors)
    val () = asked(root, "two_files_have_two_identities", s_two_files_have_two_identities, errors)
    val () = asked(root, "stamp_goes_with_the_file", s_stamp_goes_with_the_file, errors)
    val () = asked(root, "questions_tell_what_is_there", s_questions_tell_what_is_there, errors)
    val () = asked(root, "write_replaces_the_whole_file", s_write_replaces_the_whole_file, errors)
    val () = asked(root, "write_leaves_no_other_file", s_write_leaves_no_other_file, errors)
    val () = asked(root, "failed_write_changes_nothing", s_failed_write_changes_nothing, errors)
    val () = asked(root, "counted_write_is_whole_or_none", s_counted_write_is_whole_or_none, errors)
    val () = asked(root, "make_dir_wants_a_free_name", s_make_dir_wants_a_free_name, errors)
    val () = asked(root, "rename_moves_a_file", s_rename_moves_a_file, errors)
    val () = asked(root, "failed_rename_changes_nothing", s_failed_rename_changes_nothing, errors)
    val () = asked(
        root,
        "rename_keeps_files_and_directories_apart",
        s_rename_keeps_files_and_directories_apart,
        errors
    )
    val () = asked(
        root,
        "rename_moves_a_directory_with_its_tree",
        s_rename_moves_a_directory_with_its_tree,
        errors
    )
    val () = asked(root, "swap_changes_places", s_swap_changes_places, errors)
    val () = asked(root, "swap_wants_both", s_swap_wants_both, errors)
    val () = asked(root, "swap_hands_over_what_was_there", s_swap_hands_over_what_was_there, errors)
    val () = asked(root, "rename_new_wants_a_free_name", s_rename_new_wants_a_free_name, errors)
    val () = asked(root, "unlink_removes_a_file_alone", s_unlink_removes_a_file_alone, errors)
    val () = asked(
        root,
        "remove_dir_removes_an_empty_one_alone",
        s_remove_dir_removes_an_empty_one_alone,
        errors
    )
    val () = asked(root, "copy_makes_a_second_file", s_copy_makes_a_second_file, errors)
    val () = asked(root, "failed_copy_leaves_nothing", s_failed_copy_leaves_nothing, errors)
    val () = asked(root, "unknown_birth_writes_nothing", s_unknown_birth_writes_nothing, errors)
    val () = asked(root, "kept_time_is_read_back", s_kept_time_is_read_back, errors)
    val () = asked(root, "kept_time_wants_a_file", s_kept_time_wants_a_file, errors)
    val () = asked(root, "kept_time_goes_with_the_file", s_kept_time_goes_with_the_file, errors)
    val () = asked(root, "open_dir_tells_of_no_directory", s_open_dir_tells_of_no_directory, errors)
    val () = asked(root, "listing_tells_every_entry_once", s_listing_tells_every_entry_once, errors)
    val () = asked(root, "empty_directory_lists_nothing", s_empty_directory_lists_nothing, errors)
    val () = asked(root, "names_are_bytes_of_utf8", s_names_are_bytes_of_utf8, errors)
    val () = asked(root, "dots_in_names_are_plain", s_dots_in_names_are_plain, errors)
    val () = asked(root, "longest_name_is_listed_whole", s_longest_name_is_listed_whole, errors)
    val () = asked(root, "longest_name_in_letters", s_longest_name_in_letters, errors)
    val () = asked(
        root,
        "file_of_the_longest_name_is_saved",
        s_file_of_the_longest_name_is_saved,
        errors
    )
    val () = asked(root, "longer_name_is_refused", s_longer_name_is_refused, errors)
    val () = asked(root, "deep_tree_is_a_tree", s_deep_tree_is_a_tree, errors)
    val () = asked(root, "directory_opens_in_an_open_one", s_directory_opens_in_an_open_one, errors)
    val () =
        asked(root, "open_directory_tells_of_no_entry", s_open_directory_tells_of_no_entry, errors)
    val () = asked(root, "no_directory_means_a_path", s_no_directory_means_a_path, errors)
    val () = asked(root, "removals_in_an_open_directory", s_removals_in_an_open_directory, errors)
    val () = asked(
        root,
        "open_directory_is_meant_whatever_its_path",
        s_open_directory_is_meant_whatever_its_path,
        errors
    )
    val () = asked(root, "copy_name_is_of_its_path", s_copy_name_is_of_its_path, errors)
    val () = asked(root, "copy_path_has_its_folder", s_copy_path_has_its_folder, errors)
    val () = asked(root, "longest_name_has_a_copy", s_longest_name_has_a_copy, errors)
    val () =
        asked(root, "working_directory_is_a_directory", s_working_directory_is_a_directory, errors)
    val () = asked(root, "temp_dir_is_new_or_none", s_temp_dir_is_new_or_none, errors)
in
end

#endif
