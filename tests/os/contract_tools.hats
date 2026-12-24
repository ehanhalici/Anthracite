#ifndef ANTHRACITE_CONTRACT_TOOLS_HATS
#define ANTHRACITE_CONTRACT_TOOLS_HATS

(* What the contracts of the operating system's faces are written with (files_contract.hats,
   watch_contract.hats). A sentence of a contract is a name and whether it holds; the runner that includes
   the contract is built once over each backend. Paths are given as a directory and a name in it. *)

(* ---- Sentences ------------------------------------------------------------------ *)

(* What the runner knows of a sentence before it asks: one a backend is known to break is named by its
   runner, and is wrong as well once it holds. *)
datatype SentenceIs =
    | SentenceHolds
    | SentenceKnownBroken

extern fun sentence_known(name: string): SentenceIs

fun sentence_told(name: string, told: string, wrong: natLte(1), errors: &Nat >> _): void = let
    val () = println!("sentence=", name, " status=", told)
in
    errors := errors + wrong
end

fun sentence(name: string, holds: bool, errors: &Nat >> _): void =
    case+ sentence_known(name) of
    | SentenceHolds() =>
        if holds then
            sentence_told(name, "ok", 0, errors)
        else
            sentence_told(name, "broken", 1, errors)
    | SentenceKnownBroken() =>
        if holds then
            sentence_told(name, "holds_but_listed_as_broken", 1, errors)
        else
            sentence_told(name, "known_broken", 0, errors)

(* ---- One call on a path in a directory --------------------------------------------- *)

fun is_done(r: Effected): bool =
    case+ r of
    | ~EffectDone() => true
    | ~EffectFailed(_) => false

(* A failure that says why with the reason an effect has. *)
fun is_failed(r: Effected): bool =
    case+ r of
    | ~EffectDone() => false
    | ~EffectFailed(e) => (
            case+ e of
            | IngressIoFailed() => true
            | IngressMissing() => false
            | IngressTooLarge() => false
            | IngressBadUtf8() => false
            | IngressOutOfRange() => false
            | IngressMalformed() => false
        )

fun text_buf(text: string): Buf = need_path(text)

fun saved(root: string, name: string, text: string): Effected = let
    val path = need_path_in(root, name)
    val bytes = text_buf(text)
    val r = write_file(buf_cstr(path), bytes)
    val () = buf_free(bytes)
    val () = buf_free(path)
in
    r
end

fun made_dir(root: string, name: string): Effected = let
    val path = need_path_in(root, name)
    val r = make_dir(buf_cstr(path))
    val () = buf_free(path)
in
    r
end

fun made_empty(root: string, name: string): Effected = let
    val path = need_path_in(root, name)
    val r = create_empty_file(buf_cstr(path))
    val () = buf_free(path)
in
    r
end

fun unlinked(root: string, name: string): Effected = let
    val path = need_path_in(root, name)
    val r = unlink_file(buf_cstr(path))
    val () = buf_free(path)
in
    r
end

fun removed_dir(root: string, name: string): Effected = let
    val path = need_path_in(root, name)
    val r = remove_dir(buf_cstr(path))
    val () = buf_free(path)
in
    r
end

fun renamed(root: string, src: string, dst: string): Effected = let
    val a = need_path_in(root, src)
    val b = need_path_in(root, dst)
    val r = rename_path(buf_cstr(a), buf_cstr(b))
    val () = buf_free(a)
    val () = buf_free(b)
in
    r
end

fun renamed_new(root: string, src: string, dst: string): Effected = let
    val a = need_path_in(root, src)
    val b = need_path_in(root, dst)
    val r = rename_new(buf_cstr(a), buf_cstr(b))
    val () = buf_free(a)
    val () = buf_free(b)
in
    r
end

fun swapped(root: string, one: string, other: string): Effected = let
    val a = need_path_in(root, one)
    val b = need_path_in(root, other)
    val r = swap_paths(buf_cstr(a), buf_cstr(b))
    val () = buf_free(a)
    val () = buf_free(b)
in
    r
end

fun copied(root: string, src: string, dst: string): Effected = let
    val a = need_path_in(root, src)
    val b = need_path_in(root, dst)
    val r = copy_file(buf_cstr(a), buf_cstr(b))
    val () = buf_free(a)
    val () = buf_free(b)
in
    r
end

(* ---- What is there -------------------------------------------------------------- *)

(* Whether the file is there with exactly the bytes of text. *)
fun holds_text(root: string, name: string, text: string): bool = let
    val path = need_path_in(root, name)
    val r = text_file_read(buf_cstr(path))
    val () = buf_free(path)
in
    case+ r of
    | ~TextFileError(_) => false
    | ~TextFile(now) => let
            val wanted = text_buf(text)
            val n = buf_len(wanted)
            val same = buf_len(now) = n andalso buf_range_eq(now, 0, wanted, 0, n)
            val () = buf_free(wanted)
            val () = buf_free(now)
        in
            same
        end
end

fun is_there(root: string, name: string): bool = let
    val path = need_path_in(root, name)
    val r = path_exists(buf_cstr(path))
    val () = buf_free(path)
in
    r
end

fun is_dir_there(root: string, name: string): bool = let
    val path = need_path_in(root, name)
    val r = path_is_dir(buf_cstr(path))
    val () = buf_free(path)
in
    r
end

fun stamp_there(root: string, name: string): PathStamp = let
    val path = need_path_in(root, name)
    val stamp = path_stamp(buf_cstr(path))
    val () = buf_free(path)
in
    stamp
end

fun size_there(root: string, name: string): [r:int | r >= ~1] int(r) = let
    val path = need_path_in(root, name)
    val size = file_size(buf_cstr(path))
    val () = buf_free(path)
in
    size
end

(* Every question about the path says that nothing is there. *)
fun is_nothing(root: string, name: string): bool = let
    val stamp = stamp_there(root, name)
in
    if is_there(root, name) then
        false
    else if is_dir_there(root, name) then
        false
    else if stamp.exists then
        false
    else
        size_there(root, name) = ~1
end

(* ---- Listings ------------------------------------------------------------------- *)

macdef LISTING_MAX = 100000

(* How a directory lists the entry of one name, and how many entries it has: "." and "..", which a system
   may tell of, are not counted. *)
datatype ListedAs =
    | ListedNot
    | ListedFile
    | ListedDir
    (* more than once, or the listing broke off *)
    | ListedWrong

typedef Listing = @{
    entries = Nat,
    wanted = ListedAs
}

fun listed_again(was: ListedAs, now: ListedAs): ListedAs =
    case+ was of
    | ListedNot() => now
    | ListedFile() => ListedWrong()
    | ListedDir() => ListedWrong()
    | ListedWrong() => ListedWrong()

fun is_dots(name: string): bool = cstr_same(name, ".") orelse cstr_same(name, "..")

(* An entry of kind kind and that name, met in a listing. *)
fun listing_met(l: Listing, dir: string, name: string, wanted: string, kind: ListedAs): Listing =
    if is_dots(name) then
        l
    else if cstr_same(name, wanted) then
        @{entries = l.entries + 1, wanted = listed_again(l.wanted, kind)}
    else
        @{entries = l.entries + 1, wanted = l.wanted}

fun kind_asked(dir: string, name: string): ListedAs =
    if is_dir_there(dir, name) then
        ListedDir()
    else
        ListedFile()

fun listing_read{n:nat} .<n>. (
    left: int(n),
    d: ptr,
    dir: string,
    wanted: string,
    l: Listing
): Listing =
    if left = 0 then
        @{entries = l.entries, wanted = ListedWrong()}
    else let
        val room = bufn_make(DIR_NAME_BYTES)
        val entry = dir_next_entry(d, room, DIR_NAME_BYTES)
        val name = buf_index_close(room)
        val () = buf_trim_nul(name)
        val () = buf_terminate(name)
        val c_name = buf_cstr(name)
    in
        case+ entry of
        | ~DirNextEnd() => let
                val () = buf_free(name)
            in
                l
            end
        | ~DirNextFailed(_) => let
                val () = buf_free(name)
            in
                @{entries = l.entries, wanted = ListedWrong()}
            end
        | ~DirNextFile() => let
                val more = listing_met(l, dir, c_name, wanted, ListedFile())
                val () = buf_free(name)
            in
                listing_read(left - 1, d, dir, wanted, more)
            end
        | ~DirNextSub() => let
                val more = listing_met(l, dir, c_name, wanted, ListedDir())
                val () = buf_free(name)
            in
                listing_read(left - 1, d, dir, wanted, more)
            end
        | ~DirNextUnknown() => let
                val more = listing_met(l, dir, c_name, wanted, kind_asked(dir, c_name))
                val () = buf_free(name)
            in
                listing_read(left - 1, d, dir, wanted, more)
            end
    end

(* The listing of the directory at path; one that does not open has a wrong entry. *)
fun listing_at(path: string, wanted: string): Listing = let
    var d: ptr?
in
    case+ open_dir(path, d) of
    | ~DirIsOpen() => let
            val l = listing_read(LISTING_MAX, d, path, wanted, @{entries = 0, wanted = ListedNot()})
            val () = dir_close(d)
        in
            l
        end
    | ~DirIsAbsent() => @{entries = 0, wanted = ListedWrong()}
    | ~DirNotOpened(_) => @{entries = 0, wanted = ListedWrong()}
end

fun listing_there(root: string, name: string, wanted: string): Listing = let
    val path = need_path_in(root, name)
    val l = listing_at(buf_cstr(path), wanted)
    val () = buf_free(path)
in
    l
end

fun is_listed_file(l: Listing): bool =
    case+ l.wanted of
    | ListedFile() => true
    | ListedDir() => false
    | ListedNot() => false
    | ListedWrong() => false

fun is_listed_dir(l: Listing): bool =
    case+ l.wanted of
    | ListedDir() => true
    | ListedFile() => false
    | ListedNot() => false
    | ListedWrong() => false

fun is_listed_whole(l: Listing): bool =
    case+ l.wanted of
    | ListedWrong() => false
    | ListedDir() => true
    | ListedFile() => true
    | ListedNot() => true

(* The directory name in root was listed to its end and has that many entries. *)
fun has_entries{n:nat}(root: string, name: string, n: int(n)): bool = let
    val l = listing_there(root, name, "")
in
    if is_listed_whole(l) then
        l.entries = n
    else
        false
end

#endif
