(* The files of tests/win/data (tests/win/keyboard_oracle.py says what is in them and makes them), read as
   bytes: what is asked beyond the end of a file is 0. *)
#ifndef ANTHRACITE_TEST_KEYBOARD_DATA_HATS
#define ANTHRACITE_TEST_KEYBOARD_DATA_HATS

staload "mem.sats"
staload "foundation/arith.sats"
staload _ = "foundation/arith.dats"
staload "data_text/source/text_source.sats"
staload "os/files.sats"

(* The quotient and the remainder of naturals, with their bounds. *)
overload / with arith_ndiv of 30
overload % with arith_nmod of 30

(* Empty when the file is not there. *)
fn data_read(path: string): [n:nat | n <= SZ_MAX] BufN(n) =
    case+ text_file_read(path) of
    | ~TextFile(b) => buf_index_open(b)
    | ~TextFileError(_) => buf_index_open(buf_make(1))

fn byte_at{n:nat}(data: !BufN(n), i: Nat): natLt(256) =
    if i < bufn_len(data) then
        bufn_get(data, i)
    else
        0

fn word_at{n:nat}(data: !BufN(n), i: Nat): natLt(65536) =
    byte_at(data, i) + 256 * byte_at(data, i + 1)

(* Of the four bytes the last is below 128: no symbol needs more. *)
fn long_at{n:nat}(data: !BufN(n), i: Nat): Nat =
    word_at(data, i) + 65536 * (word_at(data, i + 2) % 32768)

(* Whether the n bytes typed are those of the data at i. *)
fun bytes_same{m,k,n,j:nat | j <= n; n <= k} .<n-j>. (
    data: !BufN(m),
    i: Nat,
    typed: !BufN(k),
    n: int(n),
    j: int(j)
): bool =
    if j < n then (
        if byte_at(data, i + j) = bufn_get(typed, j) then
            bytes_same(data, i, typed, n, j + 1)
        else
            false
    ) else
        true

#endif
