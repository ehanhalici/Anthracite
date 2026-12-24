(* Reading, writing and ending a file through its open descriptor, for the files_*.dats of this directory. A
   call a signal cut short is asked again; every other failure is told. *)
staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "os_posix/descriptor.sats"

(* What one read of at most n bytes into b answers: the bytes read, 0 at the end of the file, ~1 when it
   failed. That it is at most n is the system's word: the caller tests it. The _array forms are the same
   over bytes that are not a buffer's own: the block of a copy, which stands on the stack. *)
fun fd_read{d:nat}{c:nat}{n:pos | n <= c}(
    pf: !FdHeld(d) | fd: int(d),
    b: !BufN(c),
    n: int(n)
):<!wrt> [r:int | r >= ~1] int(r)
fun fd_read_array{d:nat}{l:addr}{c:nat}{n:pos | n <= c}(
    pf: !FdHeld(d), at: !array_v(byte, l, c) | fd: int(d),
    bytes: ptr(l),
    n: int(n)
):<!wrt> [r:int | r >= ~1] int(r)
(* The first n bytes of b, all of them: a write that takes only a part goes on from there. *)
fun fd_write{d:nat}{c,n:nat | n <= c; n <= SZ_MAX}(
    pf: !FdHeld(d) | fd: int(d),
    b: !BufN(c),
    n: int(n)
):<!wrt> Effected
fun fd_write_array{d:nat}{l:addr}{c,n:nat | n <= c; n <= SZ_MAX}(
    pf: !FdHeld(d), at: !array_v(byte, l, c) | fd: int(d),
    bytes: ptr(l),
    n: int(n)
):<!wrt> Effected
(* The end of a file that was written, and how the writing went: done only when every byte was taken, the
   disk has them (fsync) and the close reported no error. The descriptor is closed in every case. *)
fun fd_finish{d:nat}(pf: FdHeld(d) | fd: int(d), written: Effected):<!wrt> Effected
(* The end of a file that was only read: nothing can be lost by it. *)
fun fd_close{d:nat}(pf: FdHeld(d) | fd: int(d)):<!wrt> void
