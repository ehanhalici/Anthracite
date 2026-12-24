#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os_linux/base/status_scan.sats"
#include "foundation/checked_ix.hats"

(* The line looked for: the key, blanks, the number, " kB". *)
fn key_char(i: natLt(6)):<> char =
    case+ i of
    | 0 => 'V'
    | 1 => 'm'
    | 2 => 'R'
    | 3 => 'S'
    | 4 => 'S'
    | _ => ':'

fn scan_at(at: StatusAt):<> StatusScan = @{at = at, seen = 0, kib = 0}

implement status_scan_start() = scan_at(StatusKey())

fn key_step(seen: natLt(6), c: char):<> StatusScan =
    if c = key_char(seen) then (
        if seen < 5 then
            @{at = StatusKey(), seen = seen + 1, kib = 0}
        else
            scan_at(StatusBlank())
    ) else if c = '\n' then
        scan_at(StatusKey())
    else
        scan_at(StatusOther())

fn other_step(c: char):<> StatusScan =
    if c = '\n' then
        scan_at(StatusKey())
    else
        scan_at(StatusOther())

fn number_scan(kib: StatusKib):<> StatusScan = @{at = StatusNumber(), seen = 0, kib = kib}

fn done_scan(kib: StatusKib):<> StatusScan = @{at = StatusDone(), seen = 0, kib = kib}

(* The value of a decimal digit, ~1 for another byte. *)
fn digit_of(c: char):<> [d:int | ~1 <= d; d < 10] int(d) = let
    val byte = int_word(char2u2int0(c))
in
    if byte < 48 then
        ~1
    else if byte < 58 then
        byte - 48
    else
        ~1
end

(* kib with the digit d behind it. *)
fn with_digit(kib: StatusKib, d: natLt(10)):<> StatusKib =
    if kib < 0 then
        ~1
    else if kib < 214748364 then
        kib * 10 + d
    else if kib > 214748364 then
        ~1
    else if d < 8 then
        kib * 10 + d
    else
        ~1

fn blank_step(c: char):<> StatusScan = let
    val d = digit_of(c)
in
    if d >= 0 then
        number_scan(d)
    else if c = ' ' then
        scan_at(StatusBlank())
    else if c = '\t' then
        scan_at(StatusBlank())
    else
        done_scan(0)
end

fn number_step(kib: StatusKib, c: char):<> StatusScan = let
    val d = digit_of(c)
in
    if d >= 0 then
        number_scan(with_digit(kib, d))
    else
        done_scan(kib)
end

implement status_scan_byte(scan, c) =
    case+ scan.at of
    | StatusKey() => key_step(scan.seen, c)
    | StatusOther() => other_step(c)
    | StatusBlank() => blank_step(c)
    | StatusNumber() => number_step(scan.kib, c)
    | StatusDone() => scan

fun scan_from{c,n,i:nat | i <= n; n <= c; c <= 1073741823} .<n-i>. (
    scan: StatusScan,
    piece: &(@[char][c]),
    n: int(n),
    i: int(i)
):<> StatusScan =
    if i < n then
        scan_from(status_scan_byte(scan, array_get_at_gint<char>(piece, i)), piece, n, i + 1)
    else
        scan

implement status_scan_piece(scan, piece, n) = scan_from(scan, piece, n, 0)

implement status_scan_done(scan) =
    case+ scan.at of
    | StatusKey() => false
    | StatusOther() => false
    | StatusBlank() => false
    | StatusNumber() => false
    | StatusDone() => true
