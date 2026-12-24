(* The runner of tests/os/verify_process.py. Its command line is what is asked about, so what to ask is in
   PROCESS_CONTRACT: "words" (the command line as it is told), "memory" (the resident memory) or "status"
   (each word after the first is a text of /proc/self/status: the memory it states). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "os_linux/base/status_scan.sats"

fn word_print{i:int}(i: int(i)): void = println!("word ", i, "=[", argument_at(i), "]")

fun words_print{e,i:int | i <= e; e <= 64} .<e-i>. (last: int(e), i: int(i)): void =
    if i < last then let
        val () = word_print(i)
    in
        words_print(last, i + 1)
    end else
        word_print(i)

(* The words, a number on each side that names none, and the first word again. *)
fn words(): void = let
    val count = argument_count()
    val () = println!("count=", count)
    val () =
        if count < 64 then
            words_print(count + 1, ~1)
        else
            ()
    val () = word_print(0)
in
    println!("count=", argument_count())
end

(* ---- A text read in pieces of size bytes ---- *)

#define ROOM 16

fun fill{n,i:nat | i <= n}{k,s:nat | k <= s; s <= ROOM} .<s-k>. (
    piece: &(@[char][ROOM]),
    size: int(s),
    k: int(k),
    text: string(n),
    i: size_t(i)
): [r:nat | r <= s; i + r - k <= n] int(r) =
    if k < size then (
        if string_is_atend(text, i) then
            k
        else let
            val () = array_set_at_gint<char>(piece, k, string_get_at(text, i))
        in
            fill(piece, size, k + 1, text, succ(i))
        end
    ) else
        k

fun scan_pieces{n,i:nat | i <= n}{s:pos | s <= ROOM} .<n-i>. (
    scan: StatusScan,
    size: int(s),
    text: string(n),
    i: size_t(i)
): StatusScan = let
    var piece = @[char][ROOM] ('\000')
    val got = fill(piece, size, 0, text, i)
in
    if got = 0 then
        scan
    else let
        val scan = status_scan_piece(scan, piece, got)
    in
        scan_pieces(scan, size, text, i + i2sz(got))
    end
end

fun sizes_agree{s:nat | s <= ROOM} .<s>. (text: string, size: int(s), kib: StatusKib): bool =
    if size = 0 then
        true
    else let
        val scan = scan_pieces(status_scan_start(), size, airlock_string(text), i2sz(0))
    in
        if scan.kib = kib then
            sizes_agree(text, size - 1, kib)
        else
            false
    end

fn status_print(text: string): void = let
    val scan = scan_pieces(status_scan_start(), ROOM, airlock_string(text), i2sz(0))
in
    println!("kib=", scan.kib, " pieces=", sizes_agree(text, ROOM - 1, scan.kib))
end

fun statuses{n,i:nat | i <= n; n <= 63} .<n-i>. (count: int(n), i: int(i)): void =
    if i < count then let
        val () = status_print(argument_at(i))
    in
        statuses(count, i + 1)
    end else
        ()

fn asked(what: string): void =
    if cstr_same(what, "words") then
        words()
    else if cstr_same(what, "memory") then
        println!("kib=", resident_kb())
    else if cstr_same(what, "status") then let
        val count = argument_count()
    in
        if count <= 63 then
            (if count >= 1 then statuses(count, 1) else ())
        else
            ()
    end else
        println!("event=process status=failed reason=usage")

implement main0() = let
    val what = environment_value("PROCESS_CONTRACT")
in
    if stropt_is_some(what) then
        asked(stropt_unsome(what))
    else
        println!("event=process status=failed reason=usage")
end
