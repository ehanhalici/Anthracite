(* Memory that another program can be given (win_wl/wl_shared_memory.sats), over the calls of POSIX. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"
staload "mem.sats"
staload "os/process.sats"
staload "os_posix/descriptor.sats"
staload "win_wl/shared_memory_c.sats"
staload "win_wl/wl_descriptor.sats"
staload "win_wl/wl_shared_memory.sats"
#include "foundation/checked_ix.hats"

(* ---- A name ---- *)

(* An object has a name between the call that makes it and the one that takes the name away: nobody else is
   told of it, and a name that is there already is no name to use. It is what follows, and the digits of the
   clock. *)
#define NAME_START "/anthracite-"
#define NAME_START_BYTES 12
#define NAME_DIGITS 19
#define NAME_BYTES 32

fun name_start{i:nat | i <= NAME_START_BYTES} .<NAME_START_BYTES-i>. (
    name: !BufN(NAME_BYTES),
    i: int(i)
):<!wrt> void =
    if i < NAME_START_BYTES then let
        val c = string_get_at_gint(NAME_START, i)
        val () = bufn_set(name, i, byte_nat(byte_of_uint(char2u2uint0(c))))
    in
        name_start(name, i + 1)
    end else
        ()

(* The last k digits of the number, from the end on. *)
fun name_digits{k:nat | k <= NAME_DIGITS}{v:nat} .<k>. (
    name: !BufN(NAME_BYTES),
    k: int(k),
    v: llint(v)
):<!wrt> void =
    if k = 0 then
        ()
    else let
        val digit = int_of_llint(v % 10LL)
        val () = bufn_set(name, NAME_START_BYTES + k - 1, 48 + digit)
    in
        name_digits(name, k - 1, v / 10LL)
    end

fn name_made():<1> Buf = let
    val name = bufn_make(NAME_BYTES)
    val () = name_start(name, 0)
    val () = name_digits(name, NAME_DIGITS, mono_ns())
    val () = bufn_set_len(name, NAME_START_BYTES + NAME_DIGITS)
    val name = buf_index_close(name)
    val () = buf_terminate(name)
in
    name
end

(* ---- The object ---- *)

(* How many names are tried: each is of another moment. *)
#define NAME_TRIES 16

(* 0600: its owner reads and writes it. *)
#define OWNER_ALONE 384u

datavtype ObjectOpening =
    | {d:nat} ObjectOpen of (FdHeld(d) | int(d))
    | ObjectNone of ()

#if defined(ANTHRACITE_ANDROID)
#then
fn object_named(name: !Buf):<!wrt> ObjectOpening = let
    prval pf = unit_v()
    val fd = os_memfd_create(pf | buf_cstr(name), 0u)
in
    if fd >= 0 then let
        prval Some_v(held) = pf
    in
        ObjectOpen(held | fd)
    end else let
        prval None_v() = pf
    in
        ObjectNone()
    end
end

#else
fn object_named(name: !Buf):<!wrt> ObjectOpening = let
    prval pf = unit_v()
    val fd = os_shm_open(pf | buf_cstr(name), O_RDWR lor O_CREAT lor O_EXCL, OWNER_ALONE)
in
    if fd >= 0 then let
        prval Some_v(held) = pf
        (* no action: a name that stays is of no harm but for its place in the list of names *)
        val _ = os_shm_unlink(buf_cstr(name))
    in
        ObjectOpen(held | fd)
    end else let
        prval None_v() = pf
    in
        ObjectNone()
    end
end

#endif

fun object_open{k:nat} .<k>. (tries: int(k)):<1> ObjectOpening =
    if tries = 0 then
        ObjectNone()
    else let
        val name = name_made()
        val opening = object_named(name)
        val () = buf_free(name)
    in
        case+ opening of
        | ~ObjectOpen(pf | fd) => ObjectOpen(pf | fd)
        | ~ObjectNone() => object_open(tries - 1)
    end

(* ---- The words ---- *)

fn words_mapped{d:nat}{w:pos | w <= SHARED_WORDS_MAX}(
    has: ObjectBytes(d, 4 * w), pf: FdHeld(d) | fd: int(d),
    w: int(w)
):<1> SharedOpening(w) = let
    val (mapped | at) =
        os_mmap(has, pf | the_null_ptr, i2sz(4 * w), PROT_READ lor PROT_WRITE, MAP_SHARED, fd, 0L)
in
    if at = MAP_FAILED then let
        prval None_v() = mapped
        val () = descriptor_close(pf | fd)
    in
        SharedNone()
    end else let
        prval Some_v(mapping) = mapped
        prval (words, held) = mapping
    in
        SharedOpen(words, held, pf | at, fd)
    end
end

fn object_filled{d:nat}{w:pos | w <= SHARED_WORDS_MAX}(
    pf: FdHeld(d) | fd: int(d),
    w: int(w)
):<1> SharedOpening(w) = let
    prval none = unit_v()
    val status = os_posix_fallocate(pf, none | fd, 0L, g1int2int_int_lint(4 * w))
    prval has = none
in
    if status = 0 then let
        prval Some_v(bytes) = has
    in
        words_mapped(bytes, pf | fd, w)
    end else let
        prval None_v() = has
        val () = descriptor_close(pf | fd)
    in
        SharedNone()
    end
end

implement shared_memory_open(words) =
    case+ object_open(NAME_TRIES) of
    | ~ObjectOpen(pf | fd) => object_filled(pf | fd, words)
    | ~ObjectNone() => SharedNone()

implement shared_memory_close(words, held | at, w) = let
    (* no action: the words are gone either way *)
    val () = seen_int(int_word(os_munmap((words, held) | at, i2sz(4 * w))))
in
end
