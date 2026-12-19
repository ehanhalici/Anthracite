#ifndef ANTHRACITE_INGRESS_DOOR_HATS
#define ANTHRACITE_INGRESS_DOOR_HATS

(* What the files of src/ingress share. The includer is strict (foundation/arith_strict.hats)
   and has staloaded mem.sats, airlock.sats and foundation/arith.sats. *)

(* The one door of src/ingress for an int the type does not know: a size, a count, a descriptor
   or a character the system or a library answered. It is read here, once, where it enters typed
   code, and the caller tests the range it needs; nothing below tests it again. *)
fn ingress_int(x: int):<> [i:int | I32_MIN <= i; i <= I32_MAX] int(i) =
    int_of_llint(llint_of_any_int(x))

(* Appends every byte of src. *)
fun append_whole(dst: &Buf >> _, src: !Buf): void = let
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
): Buf = let
    var p: Buf = buf_make(buf_len(dir) + len + 1)
    val () = append_whole(p, dir)
    val () = buf_push(p, 47)
    val () = buf_append_range(p, src, off, len)
    val () = buf_terminate(p)
in
    p
end

(* dir + "/" + name, terminated. *)
fun child_of_name(dir: !Buf, name: !Buf): Buf = let
    val () = buf_index_borrow(name)
    val p = child_of(dir, name, 0, bufn_len(name))
    val () = buf_unindex_borrow(name)
in
    p
end

#endif
