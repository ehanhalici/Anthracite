#ifndef ANTHRACITE_CHILD_PATH_HATS
#define ANTHRACITE_CHILD_PATH_HATS

(* The path of an entry from that of its directory. The includer is strict (foundation/arith_strict.hats)
   and has staloaded mem.sats, airlock.sats and foundation/arith.sats. *)

(* Appends every byte of src. *)
fun append_whole(dst: &Buf >> _, src: !Buf):<1> void = let
    val () = buf_index_borrow(src)
    val () = buf_append_whole(dst, src)
in
    buf_unindex_borrow(src)
end

(* dir + "/" + the len bytes of src at off, terminated. Room for both lengths and the slash is
   made (the terminator has the spare byte). *)
fun child_of{m:nat | m <= SZ_MAX}{o,k:nat | o + k <= m}(
    dir: !Buf,
    src: !BufN(m),
    off: int(o),
    len: int(k)
):<1> Buf = let
    var p: Buf = buf_make(buf_len(dir) + len + 1)
    val () = append_whole(p, dir)
    val () = buf_push(p, 47)
    val () = buf_append_range(p, src, off, len)
    val () = buf_terminate(p)
in
    p
end

(* dir + "/" + name, terminated. *)
fun child_of_name(dir: !Buf, name: !Buf):<1> Buf = let
    val () = buf_index_borrow(name)
    val p = child_of(dir, name, 0, bufn_len(name))
    val () = buf_unindex_borrow(name)
in
    p
end

#endif
