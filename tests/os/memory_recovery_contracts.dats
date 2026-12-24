(* What a save left beside a note becomes when the vault is opened (src/ingress/note_recovery.sats), over the
   system in memory: which file goes, which becomes a note and under what name, and which folders are looked
   into. That nothing is lost while calls fail or another program writes is asked by
   memory_replace_contracts. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/note_recovery.sats"
staload "os/beside_names.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os_memory/memory_tree.sats"
staload "os_memory/memory_act.sats"
staload "os_memory/memory_os.sats"

dynload "os_memory/memory_os.dats"

macdef VAULT = "/kasa"

(* ---- The files ---------------------------------------------------------------------------- *)

fun put(path: string, text: string): bool = memory_other(ActPuts(need_path(path), need_path(text)))

fun folder(path: string): bool = memory_other(ActMakesDir(need_path(path)))

(* The path of the file a save puts beside the note at path. *)
fun beside(path: string, use: BesideFor, number: BesideNumber): Buf = path_beside(path, use, number)

fun put_beside(path: string, use: BesideFor, number: BesideNumber, text: string): bool = let
    val place = beside(path, use, number)
    val made = put(buf_cstr(place), text)
    val () = buf_free(place)
in
    made
end

fun holds(path: string, text: string): bool =
    case+ memory_bytes(path) of
    | ~None_vt() => false
    | ~Some_vt(b) => let
            val wanted = need_path(text)
            val n = buf_len(wanted)
            val same = buf_len(b) = n andalso buf_range_eq(b, 0, wanted, 0, n)
            val () = buf_free(wanted)
            val () = buf_free(b)
        in
            same
        end

fun names_count{n:nat} .<n>. (names: Names(n), count: Nat): Nat =
    case+ names of
    | ~NamesNil() => count
    | ~NamesCons(name, _, rest) => let
            val () = buf_free(name)
        in
            names_count(rest, count + 1)
        end

(* How many entries the folder at path has. *)
fun entries(path: string): Nat = names_count(memory_names(path), 0)

(* ---- One opening --------------------------------------------------------------------------- *)

fun recovered_count{n:nat} .<n>. (notes: Recovered(n), count: Nat): Nat =
    case+ notes of
    | ~RecoveredNil() => count
    | ~RecoveredCons(path, rest) => let
            val () = buf_free(path)
        in
            recovered_count(rest, count + 1)
        end

(* The vault at path opened: how many notes were made. *)
fun opened_at(pf: !Ingress | path: string): Nat = let
    val vault = need_path(path)
    val count = recovered_count(ingress_recover_notes(pf | vault), 0)
    val () = buf_free(vault)
in
    count
end

fun opened(pf: !Ingress | ): Nat = opened_at(pf | VAULT)

fun began(): bool = let
    val () = memory_start()
in
    folder(VAULT)
end

(* ---- What the header says -------------------------------------------------------------------- *)

fun s_other_text_becomes_a_note(pf: !Ingress | ): bool =
    began()
        andalso put("/kasa/not.md", "yeni")
        andalso put_beside("/kasa/not.md", BesideStaged(), 0, "onların")
        andalso opened(pf | ) = 1
        andalso holds("/kasa/not.md", "yeni")
        andalso holds("/kasa/not (kurtarılan).md", "onların")
        andalso entries(VAULT) = 2

fun s_what_the_note_holds_is_removed(pf: !Ingress | ): bool =
    began()
        andalso put("/kasa/not.md", "aynı")
        andalso put_beside("/kasa/not.md", BesideStaged(), 0, "aynı")
        andalso put_beside("/kasa/not.md", BesideOld(), 0, "aynı")
        andalso opened(pf | ) = 0
        andalso entries(VAULT) = 1

(* The unsaved copy and its base, for a note that is there. *)
fun put_copy(note: string, text: string, base: string): bool = let
    val copy = vfs_path_of(note)
    val base_path = base_beside(vfs_name_of(note))
    val made = put(buf_cstr(copy), text) andalso put(buf_cstr(base_path), base)
    val () = buf_free(copy)
    val () = buf_free(base_path)
in
    made
end

fun s_the_base_of_the_unsaved_copy_is_removed(pf: !Ingress | ): bool =
    began()
        andalso put("/kasa/not.md", "diskteki")
        andalso put_copy("/kasa/not.md", "düzenlenen", "eski")
        andalso put_beside("/kasa/not.md", BesideStaged(), 0, "eski")
        andalso opened(pf | ) = 0
        andalso entries(VAULT) = 1

(* Whether the file put_beside made is there still, with the text. *)
fun waits_beside(path: string, use: BesideFor, number: BesideNumber, text: string): bool = let
    val place = beside(path, use, number)
    val there = holds(buf_cstr(place), text)
    val () = buf_free(place)
in
    there
end

(* The new text of a save that was cut off, which the unsaved copy has too, and the vault opened: the file is
   as it was and no note was made of it. *)
fun waiting_opened(pf: !Ingress | use: BesideFor): bool =
    began()
        andalso put("/kasa/not.md", "eski")
        andalso put_copy("/kasa/not.md", "düzenlenen", "eski")
        andalso put_beside("/kasa/not.md", use, 0, "düzenlenen")
        andalso opened(pf | ) = 0
        andalso waits_beside("/kasa/not.md", use, 0, "düzenlenen")
        andalso holds("/kasa/not.md", "eski")
        andalso entries(VAULT) = 2

fun s_what_only_the_unsaved_copy_holds_waits(pf: !Ingress | ): bool =
    waiting_opened(pf | BesideStaged()) andalso waiting_opened(pf | BesideOld())

(* The system starts again: the copies in memory are gone. *)
fun copies_gone(note: string): bool = let
    val copy = memory_other(ActUnlinks(vfs_path_of(note)))
    val base = memory_other(ActUnlinks(base_beside(vfs_path_of(note))))
in
    copy andalso base
end

fun s_what_waited_becomes_a_note_without_the_copy(pf: !Ingress | ): bool =
    waiting_opened(pf | BesideStaged())
        andalso copies_gone("/kasa/not.md")
        andalso opened(pf | ) = 1
        andalso holds("/kasa/not (kurtarılan).md", "düzenlenen")
        andalso holds("/kasa/not.md", "eski")
        andalso entries(VAULT) = 2

(* The note saved with the text over what it held. *)
fun saved(pf: !Ingress | text: string): bool = let
    val was = NoteWasBytes(need_path("eski"))
    val answer = ingress_answer(pf | NeedReplace(need_path("/kasa/not.md"), was, need_path(text)))
in
    case+ answer_replaced(answer) of
    | ~NoteReplaceDone(_, _) => true
    | ~NoteReplaceBoth(_, _, kept) => let
            val () = buf_free(kept)
        in
            false
        end
    | ~NoteReplaceForeign() => false
    | ~NoteReplaceGone() => false
    | ~NoteReplaceFailed(_) => false
end

(* The save itself leaves the file where it is; the note has the text at the next opening, and the file goes. *)
fun s_what_waited_goes_once_the_note_is_saved(pf: !Ingress | ): bool =
    waiting_opened(pf | BesideStaged())
        andalso saved(pf | "düzenlenen")
        andalso holds("/kasa/not.md", "düzenlenen")
        andalso waits_beside("/kasa/not.md", BesideStaged(), 0, "düzenlenen")
        andalso entries(VAULT) = 2
        andalso opened(pf | ) = 0
        andalso holds("/kasa/not.md", "düzenlenen")
        andalso entries(VAULT) = 1

(* Another text is saved: the one that waited is nowhere else then and is a note of its own. *)
fun s_what_waited_is_kept_from_another_text(pf: !Ingress | ): bool =
    waiting_opened(pf | BesideStaged())
        andalso saved(pf | "sonraki")
        andalso opened(pf | ) = 1
        andalso holds("/kasa/not.md", "sonraki")
        andalso holds("/kasa/not (kurtarılan).md", "düzenlenen")
        andalso entries(VAULT) = 2

(* The copies are in memory: they do not count when the note is gone. *)
fun s_copies_do_not_stand_for_a_note(pf: !Ingress | ): bool =
    began()
        andalso put_copy("/kasa/not.md", "düzenlenen", "eski")
        andalso put_beside("/kasa/not.md", BesideStaged(), 0, "düzenlenen")
        andalso opened(pf | ) = 1
        andalso holds("/kasa/not (kurtarılan).md", "düzenlenen")

fun s_half_a_text_is_removed(pf: !Ingress | ): bool =
    began()
        andalso put("/kasa/not.md", "bütün")
        andalso put_beside("/kasa/not.md", BesideNew(), 0, "yar")
        andalso put_beside("/kasa/not.md", BesideNew(), 1, "")
        andalso opened(pf | ) = 0
        andalso holds("/kasa/not.md", "bütün")
        andalso entries(VAULT) = 1

fun s_what_was_taken_away_gets_its_name_back(pf: !Ingress | ): bool =
    began()
        andalso put_beside("/kasa/not.md", BesideOld(), 0, "notun")
        andalso opened(pf | ) = 1
        andalso holds("/kasa/not.md", "notun")
        andalso entries(VAULT) = 1

fun s_a_note_that_is_there_is_not_replaced(pf: !Ingress | ): bool =
    began()
        andalso put("/kasa/not.md", "bugünkü")
        andalso put_beside("/kasa/not.md", BesideOld(), 500, "önceki")
        andalso opened(pf | ) = 1
        andalso holds("/kasa/not.md", "bugünkü")
        andalso holds("/kasa/not (kurtarılan).md", "önceki")

fun s_names_are_numbered(pf: !Ingress | ): bool =
    began()
        andalso put("/kasa/not.md", "a")
        andalso put("/kasa/not (kurtarılan).md", "b")
        andalso put("/kasa/not (kurtarılan 2).md", "c")
        andalso put_beside("/kasa/not.md", BesideStaged(), 0, "d")
        andalso opened(pf | ) = 1
        andalso holds("/kasa/not (kurtarılan).md", "b")
        andalso holds("/kasa/not (kurtarılan 2).md", "c")
        andalso holds("/kasa/not (kurtarılan 3).md", "d")

fun s_what_was_recovered_before_is_removed(pf: !Ingress | ): bool =
    began()
        andalso put("/kasa/not.md", "a")
        andalso put("/kasa/not (kurtarılan).md", "b")
        andalso put("/kasa/not (kurtarılan 2).md", "c")
        andalso put_beside("/kasa/not.md", BesideStaged(), 0, "c")
        andalso opened(pf | ) = 0
        andalso entries(VAULT) = 3

fun s_earlier_versions_file_is_recovered(pf: !Ingress | ): bool =
    began()
        andalso folder("/kasa/alt")
        andalso put("/kasa/.anthracite.tmp", "bir")
        andalso put("/kasa/alt/.anthracite.tmp", "iki")
        andalso put("/kasa/alt/kurtarılan not.md", "üç")
        andalso opened(pf | ) = 2
        andalso holds("/kasa/kurtarılan not.md", "bir")
        andalso holds("/kasa/alt/kurtarılan not.md", "üç")
        andalso holds("/kasa/alt/kurtarılan not 2.md", "iki")

fun s_the_kind_is_kept(pf: !Ingress | ): bool =
    began()
        andalso put_beside("/kasa/v1.2 taslak.txt", BesideStaged(), 0, "a")
        andalso put_beside("/kasa/türsüz", BesideStaged(), 0, "b")
        andalso put_beside("/kasa/Dr. Ali ile görüşme", BesideStaged(), 0, "c")
        andalso opened(pf | ) = 3
        andalso holds("/kasa/v1.2 taslak (kurtarılan).txt", "a")
        andalso holds("/kasa/türsüz (kurtarılan)", "b")
        andalso holds("/kasa/Dr. Ali ile görüşme (kurtarılan)", "c")

(* ---- Long names ---- *)

fun repeated{k:nat} .<k>. (b: &Buf >> _, left: int(k), text: string): void =
    if left > 0 then let
        val () = buf_push_cstr(b, text)
    in
        repeated(b, left - 1, text)
    end

(* "/kasa/", so many times "ş" (two bytes), and the rest. *)
fun long_path(count: Nat, rest: string): Buf = let
    var b: Buf = need_path("/kasa/")
    val () = repeated(b, count, "ş")
    val () = buf_push_cstr(b, rest)
    val () = buf_terminate(b)
in
    b
end

(* A name of 255 bytes: a letter is not cut, the kind stays, the note is found by its hash. *)
fun s_a_long_name_is_cut_at_a_letter(pf: !Ingress | ): bool = let
    val note = long_path(126, ".md")
    (* " (kurtarılan).md" has 17 bytes: 119 letters of two fit before it *)
    val wanted = long_path(119, " (kurtarılan).md")
    val held =
        began()
            andalso put(buf_cstr(note), "bugünkü")
            andalso put_beside(buf_cstr(note), BesideStaged(), 0, "onların")
            andalso opened(pf | ) = 1
            andalso holds(buf_cstr(note), "bugünkü")
            andalso holds(buf_cstr(wanted), "onların")
            andalso buf_len(wanted) - 6 <= 255
    val () = buf_free(note)
    val () = buf_free(wanted)
in
    held
end

(* What the note of a long name holds is known to be its own, though its name was cut beside it. *)
fun s_a_long_name_is_compared(pf: !Ingress | ): bool = let
    val note = long_path(126, ".md")
    val held =
        began()
            andalso put(buf_cstr(note), "aynı")
            andalso put_beside(buf_cstr(note), BesideStaged(), 7, "aynı")
            andalso opened(pf | ) = 0
            andalso entries(VAULT) = 1
    val () = buf_free(note)
in
    held
end

(* The note is gone and its name was cut: what is left of it stands for it, as a note. *)
fun s_a_cut_name_becomes_a_note(pf: !Ingress | ): bool = let
    val note = long_path(126, ".md")
    val wanted = long_path(100, " (kurtarılan).md")
    val held =
        began()
            andalso put_beside(buf_cstr(note), BesideStaged(), 0, "onların")
            andalso opened(pf | ) = 1
            andalso holds(buf_cstr(wanted), "onların")
    val () = buf_free(note)
    val () = buf_free(wanted)
in
    held
end

(* ---- Which folders ---- *)

fun s_every_folder_is_looked_into(pf: !Ingress | ): bool =
    began()
        andalso folder("/kasa/a")
        andalso folder("/kasa/a/b")
        andalso folder("/kasa/a/b/c")
        andalso folder("/kasa/d")
        andalso put_beside("/kasa/a/b/c/not.md", BesideStaged(), 0, "derin")
        andalso put_beside("/kasa/d/not.md", BesideStaged(), 0, "yan")
        andalso opened(pf | ) = 2
        andalso holds("/kasa/a/b/c/not (kurtarılan).md", "derin")
        andalso holds("/kasa/d/not (kurtarılan).md", "yan")

fun s_dot_folders_are_left_out(pf: !Ingress | ): bool = let
    val place = beside("/kasa/.gizli/not.md", BesideStaged(), 0)
    val held =
        began()
            andalso folder("/kasa/.gizli")
            andalso put(buf_cstr(place), "orada")
            andalso opened(pf | ) = 0
            andalso holds(buf_cstr(place), "orada")
    val () = buf_free(place)
in
    held
end

fun s_links_are_not_followed(pf: !Ingress | ): bool = let
    val place = beside("/disarida/not.md", BesideStaged(), 0)
    val held =
        began()
            andalso folder("/disarida")
            andalso put(buf_cstr(place), "dışarıda")
            andalso memory_other(ActLinks(need_path("/disarida"), need_path("/kasa/bag")))
            andalso opened(pf | ) = 0
            andalso holds(buf_cstr(place), "dışarıda")
    val () = buf_free(place)
in
    held
end

fun s_the_vault_may_be_a_link(pf: !Ingress | ): bool =
    began()
        andalso put_beside("/kasa/not.md", BesideStaged(), 0, "onların")
        andalso memory_other(ActLinks(need_path("/kasa"), need_path("/bag")))
        andalso opened_at(pf | "/bag") = 1
        andalso holds("/kasa/not (kurtarılan).md", "onların")

(* The unsaved copy is named after the note's path: a '/' at the end of the vault's does not make it another. *)
fun s_a_slash_at_the_end_changes_nothing(pf: !Ingress | ): bool =
    began()
        andalso put("/kasa/not.md", "diskteki")
        andalso put_copy("/kasa/not.md", "düzenlenen", "eski")
        andalso put_beside("/kasa/not.md", BesideStaged(), 0, "düzenlenen")
        andalso opened_at(pf | "/kasa/") = 0
        andalso waits_beside("/kasa/not.md", BesideStaged(), 0, "düzenlenen")
        andalso entries(VAULT) = 2

fun s_other_dot_files_stay(pf: !Ingress | ): bool =
    began()
        andalso put("/kasa/.gitignore", "a")
        andalso put("/kasa/.anthracite-staged-deneme.tmp", "b")
        andalso put("/kasa/.anthracite.tmp2", "c")
        andalso opened(pf | ) = 0
        andalso entries(VAULT) = 3

fun s_nothing_to_open_is_no_note(pf: !Ingress | ): bool =
    began() andalso opened_at(pf | "/yok") = 0 andalso opened_at(pf | "") = 0

(* ---- The contract ------------------------------------------------------------------------------- *)

fun asked(name: string, held: bool, errors: &Nat >> _): void =
    if held then
        ()
    else let
        val () = println!("event=memory_recovery status=failed sentence=", name)
    in
        errors := errors + 1
    end

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    var errors: Nat = 0
    val () = asked("other_text_becomes_a_note", s_other_text_becomes_a_note(pf | ), errors)
    val () =
        asked("what_the_note_holds_is_removed", s_what_the_note_holds_is_removed(pf | ), errors)
    val () = asked(
        "the_base_of_the_unsaved_copy_is_removed",
        s_the_base_of_the_unsaved_copy_is_removed(pf | ),
        errors
    )
    val () = asked(
        "what_only_the_unsaved_copy_holds_waits",
        s_what_only_the_unsaved_copy_holds_waits(pf | ),
        errors
    )
    val () = asked(
        "what_waited_becomes_a_note_without_the_copy",
        s_what_waited_becomes_a_note_without_the_copy(pf | ),
        errors
    )
    val () = asked(
        "what_waited_goes_once_the_note_is_saved",
        s_what_waited_goes_once_the_note_is_saved(pf | ),
        errors
    )
    val () = asked(
        "what_waited_is_kept_from_another_text",
        s_what_waited_is_kept_from_another_text(pf | ),
        errors
    )
    val () =
        asked("copies_do_not_stand_for_a_note", s_copies_do_not_stand_for_a_note(pf | ), errors)
    val () = asked("half_a_text_is_removed", s_half_a_text_is_removed(pf | ), errors)
    val () = asked(
        "what_was_taken_away_gets_its_name_back",
        s_what_was_taken_away_gets_its_name_back(pf | ),
        errors
    )
    val () = asked(
        "a_note_that_is_there_is_not_replaced",
        s_a_note_that_is_there_is_not_replaced(pf | ),
        errors
    )
    val () = asked("names_are_numbered", s_names_are_numbered(pf | ), errors)
    val () = asked(
        "what_was_recovered_before_is_removed",
        s_what_was_recovered_before_is_removed(pf | ),
        errors
    )
    val () = asked(
        "earlier_versions_file_is_recovered",
        s_earlier_versions_file_is_recovered(pf | ),
        errors
    )
    val () = asked("the_kind_is_kept", s_the_kind_is_kept(pf | ), errors)
    val () =
        asked("a_long_name_is_cut_at_a_letter", s_a_long_name_is_cut_at_a_letter(pf | ), errors)
    val () = asked("a_long_name_is_compared", s_a_long_name_is_compared(pf | ), errors)
    val () = asked("a_cut_name_becomes_a_note", s_a_cut_name_becomes_a_note(pf | ), errors)
    val () = asked("every_folder_is_looked_into", s_every_folder_is_looked_into(pf | ), errors)
    val () = asked("dot_folders_are_left_out", s_dot_folders_are_left_out(pf | ), errors)
    val () = asked("links_are_not_followed", s_links_are_not_followed(pf | ), errors)
    val () = asked("the_vault_may_be_a_link", s_the_vault_may_be_a_link(pf | ), errors)
    val () = asked(
        "a_slash_at_the_end_changes_nothing",
        s_a_slash_at_the_end_changes_nothing(pf | ),
        errors
    )
    val () = asked("other_dot_files_stay", s_other_dot_files_stay(pf | ), errors)
    val () = asked("nothing_to_open_is_no_note", s_nothing_to_open_is_no_note(pf | ), errors)
    val () = memory_start()
    val errors = errors + test_miss(before = mem_live())
    prval () = ingress_close(pf)
in
    println!("event=memory_recovery_contracts errors=", errors)
end
