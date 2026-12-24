(* The resident memory in the text of /proc/self/status, read byte after byte: the text may come in pieces
   of any size, and the line may be anywhere in it. No system call. *)

(* Where the reader stands. *)
datatype StatusAt =
    | StatusKey (* in the first bytes of a line, all of them those of the key so far *)
    | StatusOther (* in the rest of another line *)
    | StatusBlank (* between the key and its number *)
    | StatusNumber
    | StatusDone

(* A number of KiB, ~1 for one no int holds. *)
typedef StatusKib = [k:int | ~1 <= k; k <= 2147483647] int(k)

(* seen: the bytes of the key that were met at the start of this line. kib: the number so far, 0 before
   its first digit. *)
typedef StatusScan = @{
    at = StatusAt,
    seen = natLt(6),
    kib = StatusKib
}

fun status_scan_start():<> StatusScan
fun status_scan_byte(scan: StatusScan, c: char):<> StatusScan
(* The first n bytes of a piece. *)
fun status_scan_piece{c,n:nat | n <= c; c <= 1073741823}(
    scan: StatusScan,
    piece: &(@[char][c]),
    n: int(n)
):<> StatusScan
fun status_scan_done(scan: StatusScan):<> bool
