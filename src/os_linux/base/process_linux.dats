(* os/process.sats: what Linux tells of a process in /proc. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/process.sats"
staload "os_linux/base/process_c.sats"
staload "os_linux/base/status_scan.sats"
#include "foundation/checked_ix.hats"

(* What read(2) answered to a call for n bytes; a failed one brought none. *)
fn bytes_read{n:nat}(answer: ssize_t, n: int(n)):<> natLte(n) = let
    val got = int_word(g0int2int_ssize_int(answer))
in
    if got < 0 then 0 else if got <= n then got else 0
end

(* ---- The command line ------------------------------------------------------------------- *)

(* /proc/self/cmdline holds the words of the command line one after another, each with a NUL behind it. It
   is read once, into the room of process_c.sats, and the words are told from there: a word is a string
   for the whole run. A longer line is cut at the end of the room, and what is left of the word cut there
   is none. *)
macdef COMMAND_BYTES = 8192
macdef COMMAND_READ_MAX = 8191

(* The most words told. *)
stadef WORDS_MAX = 63

macdef WORDS_MAX = 63

typedef CommandSize = natLt(COMMAND_BYTES)

fn command_read():<!ref> CommandSize = let
    val fd = int_word(os_open_read("/proc/self/cmdline", O_RDONLY))
in
    if fd < 0 then
        0
    else let
        val answer = os_read_command(fd, COMMAND_ROOM, i2sz(COMMAND_READ_MAX))
        (* the bytes are here, whatever the end of the descriptor says *)
        val _ = os_close(fd)
    in
        bytes_read(answer, COMMAND_READ_MAX)
    end
end

(* The bytes of the command line in the room; the first to ask has them read. *)
fn command_size():<!ref> CommandSize = let
    val e = int_word(command_end_now)
in
    if e < 1 then let
        val size = command_read()
        val () = os_command_end_set(size + 1)
    in
        size
    end else if e <= COMMAND_BYTES then
        e - 1
    else
        0
end

(* Where the word after the one at o starts, or ~1 when no NUL ends that one within the n bytes. *)
fn word_after{n:nat | n < COMMAND_BYTES}{o:nat | o <= n}(
    n: int(n),
    o: int(o)
):<!ref> [r:int | r == ~1 || (o < r && r <= n)] int(r) = let
    val length = string1_length(airlock_string(os_command_text(o)))
in
    if length < i2sz(n - o) then
        o + sz2i(length) + 1
    else
        ~1
end

fun words_from{n:nat | n < COMMAND_BYTES}{o,k:nat | o <= n; k <= WORDS_MAX} .<WORDS_MAX-k>. (
    n: int(n),
    o: int(o),
    k: int(k)
):<!ref> natLte(WORDS_MAX) =
    if k < WORDS_MAX then let
        val next = word_after(n, o)
    in
        if next < 0 then k else words_from(n, next, k + 1)
    end else
        k

(* The word i words after the one at o. *)
fun word_from{n:nat | n < COMMAND_BYTES}{o,i:nat | o <= n} .<i>. (
    n: int(n),
    o: int(o),
    i: int(i)
):<!ref> string = let
    val next = word_after(n, o)
in
    if next < 0 then
        ""
    else if i = 0 then
        os_command_text(o)
    else
        word_from(n, next, i - 1)
end

implement argument_count() = words_from(command_size(), 0, 0)

implement argument_at(i) =
    if i < 0 then
        ""
    else if i < WORDS_MAX then
        word_from(command_size(), 0, i)
    else
        ""

(* ---- The resident memory ------------------------------------------------------------------ *)

(* /proc/self/status is read a piece at a time and never past STATUS_PIECES of them, 1 MiB: its one line
   without a small size of its own, the groups of the user, holds at most 65536 numbers of 11 bytes. *)
macdef PIECE_BYTES = 256
macdef STATUS_PIECES = 4096

fun status_from{k:nat} .<k>. (fd: Nat, scan: StatusScan, left: int(k)):<!ref> StatusScan =
    if left = 0 then
        scan
    else if status_scan_done(scan) then
        scan
    else let
        var piece = @[char][256] ('\000')
        val got = bytes_read(os_read_chunk(fd, piece, i2sz(PIECE_BYTES)), PIECE_BYTES)
    in
        if got = 0 then
            scan
        else let
            val scan = status_scan_piece(scan, piece, got)
        in
            status_from(fd, scan, left - 1)
        end
    end

implement resident_kb() = let
    val fd = int_word(os_open_read("/proc/self/status", O_RDONLY))
in
    if fd < 0 then
        0
    else let
        val scan = status_from(fd, status_scan_start(), STATUS_PIECES)
        (* what was read is here, whatever the end of the descriptor says *)
        val _ = os_close(fd)
    in
        scan.kib
    end
end
