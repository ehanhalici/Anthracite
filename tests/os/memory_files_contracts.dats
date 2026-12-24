(* The contract of os/files.sats over the system in memory (tests/os_memory), and what that system adds
   for the tests of its clients: a call that is told to fail changes nothing, whatever the fault, and
   another program acts between two calls. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os_memory/memory_act.sats"
staload "os_memory/memory_os.sats"
#include "./files_contract.hats"

dynload "os_memory/memory_os.dats"

implement sentence_known(name) = SentenceHolds()

fun link_made(target: string, path: string): bool =
    memory_other(ActLinks(need_path(target), need_path(path)))

fun links_made(): bool =
    is_done(make_dir("/root"))
        andalso is_done(make_dir("/root/links"))
        andalso is_done(make_dir("/root/links/dir"))
        andalso is_done(saved("/root/links", "file", "target"))
        andalso is_done(saved("/root/links", "dir/inside", "inside"))
        andalso link_made("file", "/root/links/to_file")
        andalso link_made("/root/links/dir", "/root/links/to_dir")
        andalso link_made("none", "/root/links/to_none")

(* ---- Calls that are told to fail ------------------------------------------------------- *)

datatype Effect =
    | WritesFile
    | WritesBytes
    | MakesEmpty
    | MakesDir
    | Renames
    | RenamesNew
    | Swaps
    | Unlinks
    | RemovesDir
    | Copies
    | MakesTempDir

fun call_of(effect: Effect): MemoryCall =
    case+ effect of
    | WritesFile() => CallWrite()
    | WritesBytes() => CallWrite()
    | MakesEmpty() => CallWrite()
    | MakesDir() => CallMakeDir()
    | Renames() => CallRename()
    | RenamesNew() => CallRenameNew()
    | Swaps() => CallSwap()
    | Unlinks() => CallUnlink()
    | RemovesDir() => CallRemoveDir()
    | Copies() => CallCopy()
    | MakesTempDir() => CallMakeDir()

(* Whether the call says it is done. The file a, a second one b and the empty directory d are there. *)
fun is_made(effect: Effect): bool =
    case+ effect of
    | WritesFile() => is_done(saved("/faults", "a", "new"))
    | WritesBytes() => let
            val b = need_path("new")
            val written = fs_write_buf("/faults/a", b, buf_len(b))
            val () = buf_free(b)
        in
            written = 1
        end
    | MakesEmpty() => is_done(made_empty("/faults", "new"))
    | MakesDir() => is_done(made_dir("/faults", "new"))
    | Renames() => is_done(renamed("/faults", "a", "b"))
    | RenamesNew() => is_done(renamed_new("/faults", "a", "new"))
    | Swaps() => is_done(swapped("/faults", "a", "b"))
    | Unlinks() => is_done(unlinked("/faults", "a"))
    | RemovesDir() => is_done(removed_dir("/faults", "d"))
    | Copies() => is_done(copied("/faults", "a", "new"))
    | MakesTempDir() => let
            val b = buf_make(64)
            val made = is_done(make_temp_dir(b))
            val named = not(cstr_is_empty(buf_cstr(b)))
            val () = buf_free(b)
        in
            made orelse named
        end

(* The call fails once, says so and changes nothing; the same call then works. *)
fun s_failed_effect_changes_nothing(effect: Effect, why: MemoryFault): bool = let
    val () = memory_start()
    val made =
        is_done(make_dir("/faults"))
            andalso is_done(saved("/faults", "a", "one"))
            andalso is_done(saved("/faults", "b", "two"))
            andalso is_done(made_dir("/faults", "d"))
    val changes = memory_changes()
    val () = memory_fails(call_of(effect), 1, why)
    val failed = not(is_made(effect))
    val met = memory_planned() = 0
    val unchanged = memory_changes() = changes
    val whole =
        holds_text("/faults", "a", "one")
            andalso holds_text("/faults", "b", "two")
            andalso has_entries("/faults", ".", 3)
in
    made andalso failed andalso met andalso unchanged andalso whole andalso is_made(effect)
end

datavtype EveryEffect(int) =
    | EffectsNil(0) of ()
    | {n:nat} EffectsCons(n + 1) of (Effect, EveryEffect(n))

#define :: EffectsCons

fun effects_checked{n:nat} .<n>. (xs: EveryEffect(n), why: MemoryFault, errors: &Nat >> _): void =
    case+ xs of
    | ~EffectsNil() => ()
    | ~EffectsCons(effect, rest) => let
            val holds = s_failed_effect_changes_nothing(effect, why)
            val () = sentence("failed_effect_changes_nothing", holds, errors)
        in
            effects_checked(rest, why, errors)
        end

fun faults_checked(why: MemoryFault, errors: &Nat >> _): void =
    effects_checked(
        WritesFile() :: WritesBytes() :: MakesEmpty() :: MakesDir() :: Renames() :: RenamesNew() :: Swaps() :: Unlinks() :: RemovesDir() :: Copies() :: MakesTempDir() :: EffectsNil(),
        why,
        errors
    )

(* ---- Another program, and the end of this one ---------------------------------------------- *)

fun s_other_program_acts_between_calls(): bool = let
    val () = memory_start()
    val made = is_done(saved("/", "a", "one"))
    val () = memory_before(CallSwap(), 1, ActWrites(need_path("/a"), need_path("theirs")))
    val () = memory_after(CallSwap(), 1, ActUnlinks(need_path("/b")))
    val also = is_done(saved("/", "b", "two"))
    val done = is_done(swapped("/", "a", "b"))
in
    made andalso also andalso done andalso holds_text("/", "a", "two") andalso is_nothing("/", "b")
end

(* From the call at which the program ends nothing takes effect, until it begins anew. *)
fun s_ended_program_changes_nothing(): bool = let
    val () = memory_start()
    val () = memory_ends(CallWrite(), 2)
    val first = is_done(saved("/", "a", "one"))
    val second = is_failed(saved("/", "a", "two"))
    val third = is_failed(saved("/", "b", "two"))
    val () = memory_begins_anew()
in
    first
        andalso second
        andalso third
        andalso holds_text("/", "a", "one")
        andalso is_nothing("/", "b")
        andalso is_done(saved("/", "b", "two"))
end

(* Why a read has no bytes: it broke off, or the file may not be opened, which is told as one that is missing. *)
fun s_failed_read_says_why(): bool = let
    val () = memory_start()
    val made = is_done(saved("/", "a", "one"))
    val () = memory_fails(CallRead(), 1, FaultCutShort())
    val () = memory_fails(CallRead(), 2, FaultNoRight())
    val () = memory_fails(CallRead(), 3, FaultCutShort())
    val broken = read_limited("/", "a", 9, "one")
    val closed = read_limited("/", "a", 9, "one")
    val broken_head = read_head("/", "a", 2, "on")
in
    made
        andalso is_read(broken, ReadIoFailed())
        andalso is_read(closed, ReadMissing())
        andalso is_read(broken_head, ReadIoFailed())
        andalso is_read(read_limited("/", "a", 9, "one"), ReadBytes())
end

(* The system in memory has no rights of its own: the plan says that a directory may not be opened. *)
fun s_closed_directory_is_not_absent(): bool = let
    val () = memory_start()
    val made = is_done(made_dir("/", "closed"))
    val () = memory_fails(CallOpenDir(), 1, FaultNoRight())
in
    made andalso is_closed("/", "closed")
end

(* A listing that breaks off says so. *)
fun s_broken_listing_is_told(): bool = let
    val () = memory_start()
    val made = is_done(saved("/", "a", "one"))
    val () = memory_fails(CallNextEntry(), 1, FaultCutShort())
in
    made andalso not(has_entries("/", ".", 1)) andalso has_entries("/", ".", 1)
end

implement main0() = let
    val before = mem_live()
    var errors: Nat = 0
    val () = memory_start()
    val () = sentence("links_are_made", links_made(), errors)
    val () = files_contract("/root", errors)
    val () = sentence("no_directory_stays_open", memory_open_dirs() = 0, errors)
    val () = faults_checked(FaultNoRoom(), errors)
    val () = faults_checked(FaultNoRight(), errors)
    val () = faults_checked(FaultCutShort(), errors)
    val () =
        sentence("other_program_acts_between_calls", s_other_program_acts_between_calls(), errors)
    val () = sentence("ended_program_changes_nothing", s_ended_program_changes_nothing(), errors)
    val () = sentence("closed_directory_is_not_absent", s_closed_directory_is_not_absent(), errors)
    val () = sentence("failed_read_says_why", s_failed_read_says_why(), errors)
    val () = sentence("broken_listing_is_told", s_broken_listing_is_told(), errors)
    val () = memory_start()
    val () = sentence("no_buffer_stays", before = mem_live(), errors)
in
    println!("event=memory_files_contracts errors=", errors)
end
