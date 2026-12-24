(* Memory straight from the system, for the program's allocator (core_runtime/kernel/arena.dats) alone.
   Implemented by the backend of the operating system, in the part linked into every program (its base
   directory). Every other part of the program stands on the allocator, so nothing here allocates, logs
   or waits. *)
staload "foundation/doc_pixel.sats"

(* What the system said to a request for memory. *)
datatype MemoryAnswer(bool) =
    | MemoryGiven(true) of ()
    | MemoryRefused(false) of ()

(* n addresses from start on, kept for this program: nothing of them can be read or written before it is
   committed. *)
typedef MemoryRange(n:int) = @{
    start = ptr,
    bytes = llint(n)
}

(* Keeps a range the system chooses; range is written when it is given, and only then. It takes no memory
   yet. *)
fun memory_reserve{n:pos | n <= I64_MAX}(
    bytes: llint(n),
    range: &MemoryRange(n)? >> opt(MemoryRange(n), b)
):<!wrt> #[b:bool] MemoryAnswer(b)
(* Makes the bytes from offset on readable and writable; they start as zeros. *)
fun memory_commit{r,o,n:nat | o + n <= r}(
    range: MemoryRange(r),
    offset: llint(o),
    bytes: llint(n)
):<!wrt> [b:bool] MemoryAnswer(b)
(* Gives a whole range back, committed or not. *)
fun memory_release{r:nat}(range: MemoryRange(r)):<!wrt> void

(* The three below tell the system how the bytes from offset on will be used. None of them changes a byte,
   and a system that has no such hint does nothing. *)
(* Large pages, where the system has them. *)
fun memory_prefer_large_pages{r,o,n:nat | o + n <= r}(
    range: MemoryRange(r),
    offset: llint(o),
    bytes: llint(n)
):<!wrt> void
(* The smallest pages alone: a part that is used does not make the rest resident. *)
fun memory_prefer_small_pages{r,o,n:nat | o + n <= r}(
    range: MemoryRange(r),
    offset: llint(o),
    bytes: llint(n)
):<!wrt> void
(* Committed bytes that are used soon: the system finds their pages now, which may take long. *)
fun memory_make_resident{r,o,n:nat | o + n <= r}(
    range: MemoryRange(r),
    offset: llint(o),
    bytes: llint(n)
):<!wrt> void

(* The bytes of memory the machine has, 0 when the system does not tell; held at 2^62. *)
fun memory_of_machine():<!ref> [b:nat | b <= 4611686018427387904] llint(b)
