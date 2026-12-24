(* The directory of a self test (os/files.sats make_temp_dir): made new in the folder for temporary files, the
   configuration directory of the process unless one is named already, and removed when the process exits. The
   first directory made is the one removed; ANTHRACITE_KEEP_SELFTEST_DIR, set to anything, keeps it. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/tree_removal.sats"
staload "os/process.sats"
staload "os_win/wide.sats"
staload "os_win/files_c.sats"
staload "os_win/files_path.sats"
staload "os_win/files_text.sats"
#include "foundation/checked_ix.hats"

(* The directories a removal has open below each other, and the entries it meets, at most. *)
macdef WALK_DEPTH = 64

macdef WALK_ENTRIES_MAX = 16777216

(* The directory whose path is in name with everything below it. The process ends: what stays is told to
   nobody. *)
fn directory_removed(name: Buf): void =
    case+ tree_remove(name, WALK_DEPTH, WALK_ENTRIES_MAX) of
    | ~TreeWalked(gone, cuts) => let
            val () = effect_free(gone)
        in
            listings_cut_free(cuts)
        end
    | ~TreeTooLarge(cuts) => listings_cut_free(cuts)

(* ---- The one to remove ---- *)

(* Static storage, all zeros at the start: an open lock and an empty path. *)
var selftest_block: SelftestBlock?

(* Where it is: patsopt looks through an address taken where it is used, to what the block was declared as. *)
fn selftest_room():<> [l:addr] ptr(l) = addr@ selftest_block

(* Whether the user asked to keep the directory: the variable is set, and not empty. *)
fn is_kept(): bool = let
    val kept = environment_value("ANTHRACITE_KEEP_SELFTEST_DIR")
in
    if stropt_is_some(kept) then
        not(cstr_is_empty(stropt_unsome(kept)))
    else
        false
end

(* The bytes of the room from the one numbered i on, up to a NUL. *)
fun path_pushed{i:nat | i <= SELFTEST_PATH_BYTES} .<SELFTEST_PATH_BYTES-i>. (
    bytes: &SelftestPath,
    i: int(i),
    path: &Buf >> _
): void =
    if i < SELFTEST_PATH_BYTES then let
        val c = byte_nat(bytes.[i])
    in
        if c > 0 then let
            val () = buf_push(path, c)
        in
            path_pushed(bytes, i + 1, path)
        end
    end

fn path_kept_told(): Buf = let
    val room = selftest_room()
    val (at | ()) = os_selftest_take(room)
    prval (lock, bytes) = at
    val at_path = ptr_add<byte>(room, SELFTEST_PATH_AT)
    var path: Buf = buf_make(SELFTEST_PATH_BYTES)
    val () = path_pushed(!at_path, 0, path)
    val () = os_selftest_give((lock, bytes) | room)
    val () = buf_terminate(path)
in
    path
end

(* What the process runs when it exits (os_atexit). *)
fun selftest_dir_exit(): void =
    if is_kept() then
        ()
    else
        directory_removed(path_kept_told())

(* The bytes of path and a NUL into the room. *)
fun path_kept{n:nat | n < SELFTEST_PATH_BYTES}{i:nat | i <= n} .<n-i>. (
    bytes: &SelftestPath,
    path: string(n),
    n: int(n),
    i: int(i)
):<!wrt> void =
    if i < n then let
        val () = bytes.[i] := byte_of_int(str_byte(path, i))
    in
        path_kept(bytes, path, n, i + 1)
    end else
        bytes.[i] := byte_of_int(0)

(* The first directory of the process is the one its exit removes. Without the call at exit it stays, as one
   that is kept does. *)
fn removal_asked{n:nat | n < SELFTEST_PATH_BYTES}(path: string(n), n: int(n)):<!wrt> void = let
    val room = selftest_room()
    val (at | ()) = os_selftest_take(room)
    prval (lock, bytes) = at
    val at_path = ptr_add<byte>(room, SELFTEST_PATH_AT)
    val () =
        if byte_nat(at_path->[0]) = 0 then
            if int_word(os_atexit(selftest_dir_exit)) = 0 then path_kept(!at_path, path, n, 0)
in
    os_selftest_give((lock, bytes) | room)
end

(* ---- A new directory ---- *)

macdef TEMP_UNITS_MAX = 32768

typedef AnyNat = [v:nat | v <= I64_MAX] llint(v)

fn tenth_of{v:nat | v <= I64_MAX}(v: llint(v)):<> AnyNat = let
    prval () = quotient_le{v,10}()
in
    v / 10LL
end

fn tenth(v: AnyNat):<> AnyNat = tenth_of(v)

(* The folder for temporary files as the program writes a path, without a '/' at its end; empty when the
   system names none. *)
fn temp_folder():<1> Buf = let
    val units = bufn_make(2 * TEMP_UNITS_MAX)
    val u = int_word(g0uint2int_uint_int(os_temp_path(i2u(TEMP_UNITS_MAX), bufn_ptr(units))))
    var folder: Buf = buf_make(256)
    val () =
        if u > 0 then
            if u < TEMP_UNITS_MAX then let
                val exact = text_of_wide(units, u, folder)
            in
                if exact then () else buf_clear(folder)
            end
    val () = bufn_free(units)
    val () = path_from_system(folder)
    val size = buf_len(folder)
    val () =
        if size > 3 then if buf_byte_is(folder, size - 1, 47) then buf_truncate(folder, size - 1)
in
    folder
end

(* The last left decimal digits of v, the lowest first: any order tells two numbers apart. *)
fun push_number{k:nat} .<k>. (b: &Buf >> _, v: AnyNat, left: int(k)):<1> void =
    if left > 0 then let
        val () = buf_push(b, 48 + int_of_llint(v % 10LL))
    in
        push_number(b, tenth(v), left - 1)
    end

(* The new directory's path: the clock tells its name from those before it. *)
fn path_for(folder: !Buf):<1> Buf = let
    var path: Buf = buf_clone(folder, 0)
    val () = buf_push_cstr(path, "/anthracite-selftest-")
    val () = push_number(path, mono_ns(), 19)
    val () = buf_terminate(path)
in
    path
end

(* The names tried, each of a later clock: one is taken only when another program made it at that very moment. *)
macdef TRIES_MAX = 100

(* The path of a new directory; empty when none could be made. *)
fun directory_made{k:nat} .<k>. (folder: !Buf, left: int(k)):<1> Buf =
    if left = 0 then
        buf_make(1)
    else let
        val path = path_for(folder)
    in
        case+ make_dir(buf_cstr(path)) of
        | ~EffectDone() => path
        | ~EffectFailed(_) => let
                val () = buf_free(path)
            in
                directory_made(folder, left - 1)
            end
    end

(* The variable of the process is set to value: false when it is not. *)
fn environment_set(name: string, value: !Buf):<1> bool =
    case+ wide_of_cstr(name) of
    | ~WideRefused() => false
    | ~WideReady(wide_name) => let
            val set = (
                case+ wide_of(value) of
                | ~WideRefused() => false
                | ~WideReady(wide_value) => let
                        val set =
                            int_word(os_set_environment(wide_ptr(wide_name), wide_ptr(wide_value)))
                        val () = wide_free(wide_value)
                    in
                        set <> 0
                    end
            ): bool
            val () = wide_free(wide_name)
        in
            set
        end

macdef CONFIG_VARIABLE = "ANTHRACITE_CONFIG_DIR"

(* A self test has its configuration in the directory, never the user's own; one that is named stays. *)
fn configured(path: !Buf):<1> bool =
    if stropt_is_some(environment_value(CONFIG_VARIABLE)) then
        true
    else let
        val spelled = path_spelled(path)
        val set = environment_set(CONFIG_VARIABLE, spelled)
        val () = buf_free(spelled)
    in
        set
    end

(* The path and its NUL into dst; false, and nothing written, when there is no path or no room for it. *)
fn path_put(dst: !Buf, path: !Buf):<!wrt> bool =
    if buf_len(path) = 0 then
        false
    else let
        val () = buf_index_borrow(dst)
        val put = text_into(path, dst, bufn_capacity(dst))
        val () = buf_unindex_borrow(dst)
    in
        put
    end

fn removal_noted(path: !Buf):<1> void = let
    val path = airlock_string(buf_cstr(path))
    val length = string1_length(path)
in
    if length < i2sz(SELFTEST_PATH_BYTES) then removal_asked(path, sz2i(length))
end

(* The directory at path is taken for the self test: its path is in dst and its configuration there. One that cannot be
   goes again. *)
fn directory_taken(path: !Buf, dst: !Buf):<1> Effected = let
    val put = path_put(dst, path)
    val ready = (if put then configured(path) else false): bool
in
    if ready then let
        val () = removal_noted(path)
    in
        EffectDone()
    end else let
        val () = if buf_len(path) > 0 then effect_free(remove_dir(buf_cstr(path)))
    in
        EffectFailed(IngressIoFailed())
    end
end

fn first_cleared{c:nat | c <= SZ_MAX}(dst: !BufN(c)):<!wrt> void = let
    val room = bufn_capacity(dst)
in
    if room > 0 then bufn_set(dst, 0, 0)
end

(* A failure leaves no path behind. *)
fn path_or_none(dst: !Buf, taken: Effected):<!wrt> Effected =
    case+ taken of
    | ~EffectDone() => EffectDone()
    | ~EffectFailed(e) => let
            val () = buf_index_borrow(dst)
            val () = first_cleared(dst)
            val () = buf_unindex_borrow(dst)
        in
            EffectFailed(e)
        end

implement make_temp_dir(dst) = let
    val folder = temp_folder()
    val path = (
        if buf_len(folder) > 0 then
            directory_made(folder, TRIES_MAX)
        else
            buf_make(1)
    ): Buf
    val taken = directory_taken(path, dst)
    val () = buf_free(path)
    val () = buf_free(folder)
in
    path_or_none(dst, taken)
end
