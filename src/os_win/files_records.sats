(* The chains of records Windows fills a room with: the entries of a directory (FILE_FULL_DIR_INFO) and the
   changes below one (FILE_NOTIFY_INFORMATION). Each record starts with how far behind it the next one is, 0
   for the last, has the length of its name in one of its words and ends with that name. Nothing of what the bytes say is
   believed: a place is told only when it lies in the room. Pure: no call is made. *)
staload "foundation/arith.sats"
staload "mem.sats"

(* The word at o; ~1 for one from 2^31 on, which is no length and no distance in a room. *)
fun word_at{n:nat | n <= SZ_MAX}{o:nat | o + 4 <= n}(
    bytes: &(@[byte][n]),
    o: int(o)
):<> [r:int | ~1 <= r; r <= I32_MAX] int(r)

(* Where the record behind the one at o starts: 0 when that is the last, ~1 when what it says is no place of
   a record. t is the end of what was written, h the size of a record without its name. *)
fun record_next{n,t:nat | t <= n; n <= SZ_MAX}{h:nat | h >= 4}{o:nat | o + h <= t}(
    bytes: &(@[byte][n]),
    t: int(t),
    h: int(h),
    o: int(o)
):<> [r:int | r == ~1 || r == 0 || (o + h <= r && r + h <= t)] int(r)

(* The bytes of the name of the record at o, whose length is the word w bytes behind its start; ~1 when they
   do not end where the room does or before, or are half a unit. *)
fun record_name_bytes{n,t:nat | t <= n; n <= SZ_MAX}{h,w:nat | w + 4 <= h}{o:nat | o + h <= t}(
    bytes: &(@[byte][n]),
    t: int(t),
    h: int(h),
    w: int(w),
    o: int(o)
):<> [r:int | r == ~1 || (0 <= r && o + h + r <= t)] int(r)

datavtype NameRead =
    (* the name in UTF-8, terminated; it is not empty *)
    | NameRead of Buf
    (* no name, or one with half a pair of surrogates or a 0 in it: no text says it *)
    | NameUntold of ()

(* The name of k bytes at s. *)
fun name_at{n:nat | n <= SZ_MAX}{s,k:nat | s + k <= n}(
    bytes: &(@[byte][n]),
    s: int(s),
    k: int(k)
):<1> NameRead
