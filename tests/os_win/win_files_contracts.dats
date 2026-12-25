(* The runner of tests/os_win/verify_win_system.py for src/os_win/files_*.dats, in the directory at argv[1], which is
   new and empty but for what the script made: the contract every backend is held to (tests/os/files_contract.hats), and
   what Windows alone has: files another program holds or that may only be read, names that mean something else there,
   paths over 260 units, junctions, a swap that breaks off in the middle, and what becomes of the texts it leaves. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/note_recovery.sats"
staload "os/beside_names.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/threads.sats"
staload "os/tree_removal.sats"
staload "os_win/handle.sats"
staload "os_win/wide.sats"
staload "os_win/files_io.sats"
staload "os_win/files_swap.sats"
#include "./../os/files_contract.hats"

(* What Wine does otherwise than Windows, when argv[2] says that it is Wine.
   open_directory_is_meant_whatever_its_path: it removes an entry by the path its directory had when that was opened; when
     another is there by now it leaves both, and says that it removed one.
   case_of_a_name_can_change: a name that is another one in its case alone is not changed, and said to be. *)
fun wine_known(name: string): SentenceIs =
    if cstr_same(name, "open_directory_is_meant_whatever_its_path") then
        SentenceKnownBroken()
    else if cstr_same(name, "case_of_a_name_can_change") then
        SentenceKnownBroken()
    else
        SentenceHolds()

(* What src/os_win is known to break; a sentence leaves the list when the backend is mended, and is an error until
   it does.
   dots_in_names_are_plain: "..." is no name on Windows, which leaves out the dots a name ends with.
   kept_time_is_read_back, kept_time_goes_with_the_file: the time a file came into being can be set on Windows, so that is
     where keep_birth_time puts it (os/files.sats birth_time reads it), and no second record of it is kept. *)
implement sentence_known(name) =
    if cstr_same(name, "dots_in_names_are_plain") then
        SentenceKnownBroken()
    else if cstr_same(name, "kept_time_is_read_back") then
        SentenceKnownBroken()
    else if cstr_same(name, "kept_time_goes_with_the_file") then
        SentenceKnownBroken()
    else if cstr_same(argument_at(2), "wine") then
        wine_known(name)
    else
        SentenceHolds()

(* ---- Files that are held ----------------------------------------------------------------- *)

macdef READ_ACCESS = 0x80000000u
macdef OPEN_THERE = 3u

fun held_alone(): OpenAs = @{access = READ_ACCESS, share = 0u, how = OPEN_THERE, flags = 0u}

fun held_with_all(): OpenAs =
    @{access = READ_ACCESS, share = share_all(), how = OPEN_THERE, flags = 0u}

(* f runs while the file name of dir is open in that way. *)
fun while_held(dir: string, name: string, way: OpenAs, f: string -> bool): bool = let
    val path = need_path_in(dir, name)
    val opening = open_path(buf_cstr(path), way)
    val () = buf_free(path)
in
    case+ opening of
    | ~Opened(held | handle) => let
            val r = f(dir)
            val () = handle_close(held | handle)
        in
            r
        end
    | ~NotOpened(_) => false
end

fun w_held_file_is_kept(dir: string): bool = let
    fun meanwhile(dir: string): bool =
        is_failed(saved(dir, "a", "new"))
            andalso is_failed(unlinked(dir, "a"))
            andalso is_failed(renamed(dir, "a", "c"))
            andalso is_failed(renamed(dir, "b", "a"))
            andalso is_failed(swapped(dir, "a", "b"))
            andalso is_failed(swapped(dir, "b", "a"))
            andalso is_failed(copied(dir, "a", "d"))
            andalso is_there(dir, "a")
            andalso has_entries(dir, ".", 2)
in
    is_done(saved(dir, "a", "one"))
        andalso is_done(saved(dir, "b", "two"))
        andalso while_held(dir, "a", held_alone(), meanwhile)
        andalso holds_text(dir, "a", "one")
        andalso holds_text(dir, "b", "two")
        andalso is_done(saved(dir, "a", "new"))
        andalso holds_text(dir, "a", "new")
end

(* A program that reads the file and lets others do everything with it: whether a save goes through meanwhile is the
   system's to say, but it does so wholly or not at all. *)
fun w_shared_reader_costs_no_text(dir: string): bool = let
    fun meanwhile(dir: string): bool =
        if is_done(saved(dir, "a", "new")) then
            holds_text(dir, "a", "new")
        else
            holds_text(dir, "a", "one")
in
    is_done(saved(dir, "a", "one"))
        andalso while_held(dir, "a", held_with_all(), meanwhile)
        andalso has_entries(dir, ".", 1)
        andalso is_done(saved(dir, "a", "last"))
        andalso holds_text(dir, "a", "last")
        andalso has_entries(dir, ".", 1)
end

(* A scanner that holds the file for a moment: the thread takes the file "a" of the working directory, says so by a file
   and lets go after 50 ms, while a save asks for up to a sixth of a second. *)
fun hold_for_a_moment(word: ptr): ptr = let
    val () =
        case+ open_path("a", held_alone()) of
        | ~Opened(held | handle) => let
                val () = effect_free(create_empty_file("taken"))
                (* a wait that is cut short only lets go earlier *)
                val _ = thread_pause(50000)
            in
                handle_close(held | handle)
            end
        | ~NotOpened(_) => ()
in
    word
end

fun taken_seen{k:nat} .<k>. (left: int(k)): bool =
    if path_exists("taken") then
        true
    else if left > 0 then let
        val _ = thread_pause(1000)
    in
        taken_seen(left - 1)
    end else
        false

(* The working directory is the root, which is where the plain names lie. *)
fun w_save_waits_for_a_passing_holder(root: string): bool =
    is_done(saved(root, "a", "one"))
        andalso (
            case+ thread_start_detached(hold_for_a_moment, the_null_ptr) of
            | ThreadStarted() => true
            | ThreadRefused() => false
        )
        andalso taken_seen(5000)
        andalso is_done(saved(root, "a", "new"))
        andalso holds_text(root, "a", "new")
        andalso is_done(unlinked(root, "a"))
        andalso is_done(unlinked(root, "taken"))

(* The script made read_only/note ("kept"), which may only be read, and read_only/other ("other"). *)
fun w_read_only_file_is_kept(dir: string): bool =
    is_failed(saved(dir, "note", "new"))
        andalso is_failed(made_empty(dir, "note"))
        andalso is_failed(renamed(dir, "other", "note"))
        andalso is_failed(unlinked(dir, "note"))
        andalso holds_text(dir, "note", "kept")
        andalso holds_text(dir, "other", "other")
        andalso has_entries(dir, ".", 2)

(* ---- A save that was broken off ----------------------------------------------------------------- *)

(* What a run that ended in the middle of a save leaves is written over by the next: the note is as it was until
   then. The script made broken_off/note ("before") and the file such a save leaves, with other bytes in it. *)
fun w_broken_off_save_leaves_the_note(dir: string): bool =
    has_entries(dir, ".", 2)
        andalso holds_text(dir, "note", "before")
        andalso is_done(saved(dir, "note", "after"))
        andalso holds_text(dir, "note", "after")
        andalso has_entries(dir, ".", 1)

(* ---- A swap that breaks off ----------------------------------------------------------------------- *)

fun wide_in(dir: string, name: string): WideRead = let
    val path = need_path_in(dir, name)
    val w = wide_path(buf_cstr(path))
    val () = buf_free(path)
in
    w
end

(* How a swap ended, 3 for one that was never asked: a path of it was refused. *)
fun end_word(ended: SwapEnd): int =
    case+ ended of
    | SwapDone() => 0
    | SwapNotDone() => 1
    | SwapBroken() => 2

typedef OfFour = (!Wide, !Wide, !Wide, !Wide) -> SwapEnd

fun with_spare(dir: string, a: !Wide, b: !Wide, old: !Wide, f: OfFour): int =
    case+ wide_in(dir, "spare") of
    | ~WideRefused() => 3
    | ~WideReady(spare) => let
            val ended = end_word(f(a, b, old, spare))
            val () = wide_free(spare)
        in
            ended
        end

fun with_old(dir: string, a: !Wide, b: !Wide, f: OfFour): int =
    case+ wide_in(dir, "old") of
    | ~WideRefused() => 3
    | ~WideReady(old) => let
            val ended = with_spare(dir, a, b, old, f)
            val () = wide_free(old)
        in
            ended
        end

fun with_b(dir: string, a: !Wide, b_name: string, f: OfFour): int =
    case+ wide_in(dir, b_name) of
    | ~WideRefused() => 3
    | ~WideReady(b) => let
            val ended = with_old(dir, a, b, f)
            val () = wide_free(b)
        in
            ended
        end

(* f on the paths a, b, old and spare of dir. *)
fun with_four(dir: string, b_name: string, f: OfFour): int =
    case+ wide_in(dir, "a") of
    | ~WideRefused() => 3
    | ~WideReady(a) => let
            val ended = with_b(dir, a, b_name, f)
            val () = wide_free(a)
        in
            ended
        end

fun put_back(a: !Wide, b: !Wide, old: !Wide, spare: !Wide): SwapEnd =
    case+ old_put_back(old, a) of
    | OldIsBack() => SwapNotDone()
    | OldStays() => SwapBroken()

(* ERROR_UNABLE_TO_MOVE_REPLACEMENT_2 (1177): what was at a is at old, nothing at a, b as it was. *)
fun w_swap_1177_gives_the_note_back(dir: string): bool =
    is_done(saved(dir, "old", "note"))
        andalso is_done(saved(dir, "b", "new"))
        andalso with_four(dir, "b", put_back) = 1
        andalso holds_text(dir, "a", "note")
        andalso holds_text(dir, "b", "new")
        andalso has_entries(dir, ".", 2)

(* ERROR_UNABLE_TO_REMOVE_REPLACED and ERROR_UNABLE_TO_MOVE_REPLACEMENT (1175, 1176): both have the names they had. *)
fun w_swap_1175_and_1176_change_nothing(dir: string): bool =
    is_done(saved(dir, "a", "note"))
        andalso is_done(saved(dir, "b", "new"))
        andalso with_four(dir, "b", put_back) = 1
        andalso holds_text(dir, "a", "note")
        andalso holds_text(dir, "b", "new")
        andalso has_entries(dir, ".", 2)

(* Something is at a and at old, whatever the system said: neither is written over. *)
fun w_put_back_writes_over_nothing(dir: string): bool =
    is_done(saved(dir, "a", "other"))
        andalso is_done(saved(dir, "old", "note"))
        andalso is_done(saved(dir, "b", "new"))
        andalso with_four(dir, "b", put_back) = 2
        andalso holds_text(dir, "a", "other")
        andalso holds_text(dir, "old", "note")
        andalso holds_text(dir, "b", "new")

fun finished(a: !Wide, b: !Wide, old: !Wide, spare: !Wide): SwapEnd =
    swap_finished(a, b, old, spare)

fun w_second_half_ends_the_swap(dir: string): bool =
    is_done(saved(dir, "a", "new"))
        andalso is_done(saved(dir, "old", "note"))
        andalso with_four(dir, "b", finished) = 0
        andalso holds_text(dir, "a", "new")
        andalso holds_text(dir, "b", "note")
        andalso has_entries(dir, ".", 2)

(* The second half finds another file at b: the note is at a again, the new text is not lost, and neither is the file
   that came between. *)
fun w_second_half_that_fails_loses_nothing(dir: string): bool =
    is_done(saved(dir, "a", "new"))
        andalso is_done(saved(dir, "old", "note"))
        andalso is_done(saved(dir, "b", "between"))
        andalso with_four(dir, "b", finished) = 2
        andalso holds_text(dir, "a", "note")
        andalso holds_text(dir, "b", "between")
        andalso holds_text(dir, "spare", "new")
        andalso has_entries(dir, ".", 3)

fun w_second_half_without_a_folder_loses_nothing(dir: string): bool =
    is_done(saved(dir, "a", "new"))
        andalso is_done(saved(dir, "old", "note"))
        andalso with_four(dir, "none/b", finished) = 2
        andalso holds_text(dir, "a", "note")
        andalso holds_text(dir, "spare", "new")
        andalso has_entries(dir, ".", 2)

(* ---- The texts it leaves ---------------------------------------------------------------------------- *)

fun left_beside(
    dir: string,
    name: string,
    use: BesideFor,
    number: BesideNumber,
    text: string
): bool = let
    val note = need_path_in(dir, name)
    val place = path_beside(buf_cstr(note), use, number)
    val () = buf_free(note)
    val bytes = text_buf(text)
    val written = is_done(write_file(buf_cstr(place), bytes))
    val () = buf_free(bytes)
    val () = buf_free(place)
in
    written
end

(* The vault in dir is opened. *)
fun opened_as_a_vault(dir: string): bool = let
    val (pf | ()) = ingress_open()
    val vault = need_path(dir)
    val () = recovered_free(ingress_recover_notes(pf | vault))
    val () = buf_free(vault)
    prval () = ingress_close(pf)
in
    true
end

(* Ended behind the first half (the note is at the first name and nothing has its own), behind the second (what it
   held is at the other name), and before the new text was compared: each text is a note once the vault is opened. *)
fun w_left_texts_become_notes(dir: string): bool =
    is_done(made_dir(dir, "deep"))
        andalso left_beside(dir, "deep/first.md", BesideOld(), 0, "first")
        andalso is_done(saved(dir, "second.md", "new"))
        andalso left_beside(dir, "second.md", BesideOld(), 500, "theirs")
        andalso left_beside(dir, "second.md", BesideNew(), 1, "ne")
        andalso is_done(saved(dir, "third.md", "new"))
        andalso left_beside(dir, "third.md", BesideStaged(), 0, "theirs")
        andalso left_beside(dir, "third.md", BesideStaged(), 1, "new")
        andalso opened_as_a_vault(dir)
        andalso holds_text(dir, "deep/first.md", "first")
        andalso has_entries(dir, "deep", 1)
        andalso holds_text(dir, "second.md", "new")
        andalso holds_text(dir, "second (kurtarılan).md", "theirs")
        andalso holds_text(dir, "third.md", "new")
        andalso holds_text(dir, "third (kurtarılan).md", "theirs")
        andalso has_entries(dir, ".", 5)

(* ---- Names ------------------------------------------------------------------------------------------- *)

(* A name Windows reads in another way than it is written is asked of nobody. *)
fun name_is_refused(dir: string, name: string): bool = let
    val refused =
        is_failed(saved(dir, name, "x"))
            andalso is_failed(made_empty(dir, name))
            andalso is_failed(made_dir(dir, name))
            andalso is_failed(renamed(dir, "note.md", name))
            andalso is_failed(renamed_new(dir, "note.md", name))
            andalso is_failed(swapped(dir, "note.md", name))
            andalso is_failed(copied(dir, "note.md", name))
            andalso is_failed(unlinked(dir, name))
            andalso is_failed(removed_dir(dir, name))
            andalso is_nothing(dir, name)
    val () = if not(refused) then println!("event=win_files name=[", name, "] is not refused")
in
    refused andalso holds_text(dir, "note.md", "kept") andalso has_entries(dir, ".", 1)
end

fun w_other_meanings_are_refused(dir: string): bool =
    is_done(saved(dir, "note.md", "kept"))
        andalso name_is_refused(dir, "note.md:x")
        andalso name_is_refused(dir, "note.md::$DATA")
        andalso name_is_refused(dir, "note.md.")
        andalso name_is_refused(dir, "note.md ")
        andalso name_is_refused(dir, "x\\y")
        andalso name_is_refused(dir, "..\\x")
        andalso name_is_refused(dir, "CON")
        andalso name_is_refused(dir, "nul.md")
        andalso name_is_refused(dir, "aux/x")
        andalso name_is_refused(dir, "com1")
        andalso name_is_refused(dir, "LPT9.txt")
        andalso name_is_refused(dir, "CONIN$")
        andalso name_is_refused(dir, "a?")
        andalso name_is_refused(dir, "a*")
        andalso name_is_refused(dir, "a<b")
        andalso name_is_refused(dir, "a>b")
        andalso name_is_refused(dir, "a|b")
        andalso name_is_refused(dir, "a\"b")
        andalso name_is_refused(dir, "a\nb")

(* No name leads out of an open directory. *)
fun w_open_directory_is_not_left(dir: string): bool = let
    fun inside(dir: string, d: ptr): bool =
        is_failed(unlink_in(d, "../kept"))
            andalso is_failed(unlink_in(d, "..\\kept"))
            andalso is_failed(remove_dir_in(d, ".."))
            andalso is_failed(remove_dir_in(d, "../sub"))
            andalso not(is_opened(opening_in(d, "..")))
            andalso not(is_opened(opening_in(d, ".")))
            andalso not(is_opened(opening_in(d, "../sub")))
in
    is_done(made_dir(dir, "d"))
        andalso is_done(made_dir(dir, "sub"))
        andalso is_done(saved(dir, "kept", "x"))
        andalso while_open(dir, "d", inside)
        andalso holds_text(dir, "kept", "x")
        andalso is_dir_there(dir, "sub")
end

(* Names on Windows are the same in either case. *)
fun w_case_does_not_part_names(dir: string): bool =
    is_done(saved(dir, "Not.md", "one"))
        andalso holds_text(dir, "NOT.MD", "one")
        andalso is_failed(renamed_new(dir, "Not.md", "none/not.md"))
        andalso is_done(saved(dir, "NOT.md", "two"))
        andalso holds_text(dir, "Not.md", "two")
        andalso has_entries(dir, ".", 1)

fun w_case_of_a_name_can_change(dir: string): bool =
    is_done(saved(dir, "Not.md", "one"))
        andalso is_done(renamed(dir, "Not.md", "not.md"))
        andalso holds_text(dir, "not.md", "one")
        andalso has_entries(dir, ".", 1)
        andalso is_listed_file(listing_at(dir, "not.md"))

fun w_names_are_texts(dir: string): bool =
    name_goes_round(dir, "日本語 📝.md")
        andalso name_goes_round(dir, "👩‍🚀 𝔸.md")
        andalso is_done(saved(dir, "\303\274", "composed"))
        andalso is_done(saved(dir, "u\314\210", "decomposed"))
        andalso holds_text(dir, "\303\274", "composed")
        andalso is_failed(saved(dir, "\240\237.md", "x"))
        andalso has_entries(dir, ".", 2)

(* A folder takes the place of no file and no file that of a folder, whatever the call. *)
fun w_folders_and_files_stay_apart(dir: string): bool =
    is_done(saved(dir, "note", "kept"))
        andalso is_done(made_dir(dir, "empty"))
        andalso is_done(made_dir(dir, "full"))
        andalso is_done(saved(dir, "full/a", "inside"))
        andalso is_failed(renamed(dir, "empty", "note"))
        andalso is_failed(renamed_new(dir, "empty", "note"))
        andalso is_failed(swapped(dir, "note", "empty"))
        andalso is_failed(swapped(dir, "empty", "note"))
        andalso is_failed(swapped(dir, "note", "full"))
        andalso is_failed(swapped(dir, "full", "note"))
        andalso is_failed(swapped(dir, "full", "empty"))
        andalso holds_text(dir, "note", "kept")
        andalso holds_text(dir, "full/a", "inside")
        andalso has_entries(dir, "empty", 0)
        andalso has_entries(dir, ".", 3)

(* ---- Long and relative paths -------------------------------------------------------------------------- *)

fun long_made{n:nat} .<n>. (path: &Buf >> _, n: int(n)): bool =
    if n = 0 then
        true
    else let
        val () = buf_push_cstr(path, "/klasör klasör klasör klasör klasör")
        val () = buf_terminate(path)
    in
        if is_done(make_dir(buf_cstr(path))) then
            long_made(path, n - 1)
        else
            false
    end

(* A time that is kept is the one the file came into being at from then on, and one that is not is told. *)
fun is_kept_or_told(dir: string, name: string): bool = let
    val kept = is_done(kept_now(dir, name, 1000000000LL, 0))
    val born = birth_there(dir, name)
in
    kept = (born.0 andalso born.1 = 1000000000LL)
end

fun w_time_that_is_not_kept_is_told(dir: string): bool =
    is_done(saved(dir, "a", "x")) andalso is_kept_or_told(dir, "a")

(* Every call on a path of more than 400 units. *)
fun w_long_paths_are_paths(dir: string): bool = let
    var path: Buf = need_path(dir)
    val made = long_made(path, 12)
    val () = buf_terminate(path)
    val deep = buf_cstr(path)
    val r =
        made
            andalso buf_len(path) > 400
            andalso is_done(saved(deep, "a", "one"))
            andalso is_done(saved(deep, "a", "one more"))
            andalso is_done(saved(deep, "b", "two"))
            andalso is_done(swapped(deep, "a", "b"))
            andalso holds_text(deep, "a", "two")
            andalso holds_text(deep, "b", "one more")
            andalso is_done(copied(deep, "a", "c"))
            andalso is_done(renamed(deep, "c", "b"))
            andalso is_done(renamed_new(deep, "b", "d"))
            andalso is_failed(renamed_new(deep, "a", "d"))
            andalso size_there(deep, "d") = 3
            andalso is_done(made_dir(deep, "sub"))
            andalso has_entries(deep, ".", 3)
            andalso is_kept_or_told(deep, "a")
            andalso is_done(unlinked(deep, "a"))
            andalso is_done(removed_dir(deep, "sub"))
    val () = buf_free(path)
in
    r
end

(* The working directory is the root. *)
fun w_relative_paths_are_paths(root: string): bool =
    is_done(make_dir("rel"))
        andalso is_done(create_empty_file("rel/a"))
        andalso is_done(rename_path("rel/a", "./rel/../rel/b"))
        andalso size_there(root, "rel/b") = 0
        andalso is_done(unlink_file("rel/b"))
        andalso is_done(remove_dir("rel"))
        andalso is_nothing(root, "rel")

(* ---- Removal ---------------------------------------------------------------------------------------------- *)

(* The script made tree/d/to_outside, a junction or a link, and outside/kept ("kept"). *)
fun w_removal_does_not_leave_the_tree(root: string): bool = let
    val tree = need_path_in(root, "tree")
    val gone =
        case+ tree_remove(tree, 8, 100) of
        | ~TreeWalked(gone, cuts) => let
                val () = listings_cut_free(cuts)
            in
                is_done(gone)
            end
        | ~TreeTooLarge(cuts) => let
                val () = listings_cut_free(cuts)
            in
                false
            end
in
    gone andalso is_nothing(root, "tree") andalso holds_text(root, "outside/kept", "kept")
end

(* ---- Times --------------------------------------------------------------------------------------------------- *)

(* What the program does after a save over a note, so that the note keeps the time it came into being. Whether the volume
   takes it is told, not asked: Wine has none that does. *)
fun birth_told(dir: string): void = let
    val made = is_done(saved(dir, "birth", "x"))
    val kept = is_done(kept_now(dir, "birth", 86400LL, 100))
    val now = birth_there(dir, "birth")
    val stays = is_done(saved(dir, "birth", "y"))
    val after = birth_there(dir, "birth")
in
    println!(
        "event=win_files birth made=",
        made,
        " set=",
        kept,
        " reads=",
        now.1,
        ".",
        now.2,
        " saved=",
        stays,
        " then=",
        after.1
    )
end

fun made_by_the_script(
    root: string,
    dir: string,
    name: string,
    f: string -> bool,
    errors: &Nat >> _
): void = let
    val path = need_path_in(root, dir)
    val () = sentence(name, f(buf_cstr(path)), errors)
in
    buf_free(path)
end

fun windows_contract(root: string, errors: &Nat >> _): void = let
    val () = asked(root, "held_file_is_kept", w_held_file_is_kept, errors)
    val () = asked(root, "shared_reader_costs_no_text", w_shared_reader_costs_no_text, errors)
    val () = made_by_the_script(
        root,
        ".",
        "save_waits_for_a_passing_holder",
        w_save_waits_for_a_passing_holder,
        errors
    )
    val () = made_by_the_script(
        root,
        "read_only",
        "read_only_file_is_kept",
        w_read_only_file_is_kept,
        errors
    )
    val () = made_by_the_script(
        root,
        "broken_off",
        "broken_off_save_leaves_the_note",
        w_broken_off_save_leaves_the_note,
        errors
    )
    val () = asked(root, "swap_1177_gives_the_note_back", w_swap_1177_gives_the_note_back, errors)
    val () = asked(
        root,
        "swap_1175_and_1176_change_nothing",
        w_swap_1175_and_1176_change_nothing,
        errors
    )
    val () = asked(root, "put_back_writes_over_nothing", w_put_back_writes_over_nothing, errors)
    val () = asked(root, "second_half_ends_the_swap", w_second_half_ends_the_swap, errors)
    val () = asked(
        root,
        "second_half_that_fails_loses_nothing",
        w_second_half_that_fails_loses_nothing,
        errors
    )
    val () = asked(
        root,
        "second_half_without_a_folder_loses_nothing",
        w_second_half_without_a_folder_loses_nothing,
        errors
    )
    val () = asked(root, "left_texts_become_notes", w_left_texts_become_notes, errors)
    val () = asked(root, "other_meanings_are_refused", w_other_meanings_are_refused, errors)
    val () = asked(root, "open_directory_is_not_left", w_open_directory_is_not_left, errors)
    val () = asked(root, "case_does_not_part_names", w_case_does_not_part_names, errors)
    val () = asked(root, "case_of_a_name_can_change", w_case_of_a_name_can_change, errors)
    val () = asked(root, "time_that_is_not_kept_is_told", w_time_that_is_not_kept_is_told, errors)
    val () = asked(root, "names_are_texts", w_names_are_texts, errors)
    val () = asked(root, "folders_and_files_stay_apart", w_folders_and_files_stay_apart, errors)
    val () = asked(root, "long_paths_are_paths", w_long_paths_are_paths, errors)
    val () = made_by_the_script(
        root,
        ".",
        "relative_paths_are_paths",
        w_relative_paths_are_paths,
        errors
    )
    val () = made_by_the_script(
        root,
        ".",
        "removal_does_not_leave_the_tree",
        w_removal_does_not_leave_the_tree,
        errors
    )
in
    birth_told(root)
end

implement main0() = let
    val before = mem_live()
    var errors: Nat = 0
    val () = files_contract(argument_at(1), errors)
    val () = windows_contract(argument_at(1), errors)
    val () = sentence("no_buffer_stays", before = mem_live(), errors)
in
    println!("event=win_files_contracts errors=", errors)
end
