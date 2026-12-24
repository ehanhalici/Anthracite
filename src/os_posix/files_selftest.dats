(* The directory of a self test (os/files.sats make_temp_dir): made new under /tmp, the configuration
   directory of the process unless one is named already, and removed when the process exits. The first
   directory made is the one removed; ANTHRACITE_KEEP_SELFTEST_DIR, set to anything, keeps it. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/tree_removal.sats"
staload "os/process.sats"
staload "os_posix/files_c.sats"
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

(* ---- The directory ---- *)

macdef SELFTEST_TEMPLATE = "/tmp/anthracite-selftest-XXXXXX"

(* Whether the user asked to keep the directory: the variable is set, and not empty. *)
fn is_kept(): bool = let
    val kept = environment_value("ANTHRACITE_KEEP_SELFTEST_DIR")
in
    if stropt_is_some(kept) then
        not(cstr_is_empty(stropt_unsome(kept)))
    else
        false
end

(* The bytes at p from the one numbered i on, up to a NUL. *)
fun path_pushed{l:addr}{i:nat | i <= SELFTEST_DIR_BYTES} .<SELFTEST_DIR_BYTES-i>. (
    at: !array_v(byte, l, SELFTEST_DIR_BYTES) | p: ptr(l),
    i: int(i),
    path: &Buf >> _
): void =
    if i < SELFTEST_DIR_BYTES then let
        val c = byte_nat(!p.[i])
    in
        if c > 0 then let
            val () = buf_push(path, c)
        in
            path_pushed(at | p, i + 1, path)
        end
    end

fn path_kept_told(): Buf = let
    val (lent | cell) = selftest_dir_cell()
    prval (at, give_back) = lent
    var path: Buf = buf_make(SELFTEST_DIR_BYTES)
    val () = path_pushed(at | cell, 0, path)
    prval () = give_back(at)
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

(* The bytes of s from i on, and a NUL, at p. *)
fun path_kept{l:addr}{n:nat | n < SELFTEST_DIR_BYTES}{i:nat | i <= n} .<n-i>. (
    at: !array_v(byte, l, SELFTEST_DIR_BYTES) | p: ptr(l),
    s: string(n),
    n: int(n),
    i: int(i)
):<!wrt> void =
    if i < n then let
        val () = !p.[i] := byte_of_int(str_byte(s, i))
    in
        path_kept(at | p, s, n, i + 1)
    end else
        !p.[i] := byte_of_int(0)

fn is_first{l:addr}(at: !array_v(byte, l, SELFTEST_DIR_BYTES) | p: ptr(l)):<> bool =
    byte_nat(!p.[0]) = 0

(* The first directory of the process is the one its exit removes. Without the call at exit it stays
   under /tmp, as one that is kept does. *)
fn removal_asked{n:nat | n < SELFTEST_DIR_BYTES}(path: string(n), n: int(n)):<!wrt> void = let
    val (lent | cell) = selftest_dir_cell()
    prval (at, give_back) = lent
    val () =
        if is_first(at | cell) then
            if int_word(os_atexit(selftest_dir_exit)) = 0 then path_kept(at | cell, path, n, 0)
    prval () = give_back(at)
in
end

(* The template and its NUL into dst, whose room holds them. *)
fun template_put{c,n:nat | n < c; n < SELFTEST_DIR_BYTES}{i:nat | i <= n} .<n-i>. (
    dst: !BufN(c),
    s: string(n),
    n: int(n),
    i: int(i)
):<!wrt> void =
    if i < n then let
        val () = bufn_set(dst, i, str_byte(s, i))
    in
        template_put(dst, s, n, i + 1)
    end else
        bufn_set(dst, i, 0)

(* The new directory whose path is at dst, taken for the self test: its configuration is there, never the
   user's own. *)
fn directory_taken(path: string):<!wrt> Effected =
    if int_word(os_setenv("ANTHRACITE_CONFIG_DIR", path, 0)) = 0 then let
        val path = airlock_string(path)
        val length = string1_length(path)
        val () = if length < i2sz(SELFTEST_DIR_BYTES) then removal_asked(path, sz2i(length))
    in
        EffectDone()
    end else let
        (* no action: a self test without a configuration of its own does not start *)
        val () = seen_int(int_word(os_rmdir(path)))
    in
        EffectFailed(IngressIoFailed())
    end

(* The path of the new directory is at dst, whose room holds the template. *)
fn directory_made{c:nat | c >= SELFTEST_DIR_BYTES}(dst: !BufN(c)):<!wrt> Effected = let
    val template = SELFTEST_TEMPLATE
    val () = template_put(dst, template, sz2i(string1_length(template)), 0)
    val path = os_mkdtemp(bufn_ptr(dst))
in
    if stropt_is_some(path) then
        directory_taken(stropt_unsome(path))
    else
        EffectFailed(IngressIoFailed())
end

(* A failure leaves no path behind. *)
fn path_or_none{c:pos}(dst: !BufN(c), made: Effected):<!wrt> Effected =
    case+ made of
    | ~EffectDone() => EffectDone()
    | ~EffectFailed(e) => let
            val () = bufn_set(dst, 0, 0)
        in
            EffectFailed(e)
        end

fn directory_in{c:nat}(dst: !BufN(c)):<!wrt> Effected = let
    val room = bufn_capacity(dst)
in
    if room >= SELFTEST_DIR_BYTES then
        path_or_none(dst, directory_made(dst))
    else
        EffectFailed(IngressIoFailed())
end

implement make_temp_dir(dst) = let
    val () = buf_index_borrow(dst)
    val made = directory_in(dst)
    val () = buf_unindex_borrow(dst)
in
    made
end
