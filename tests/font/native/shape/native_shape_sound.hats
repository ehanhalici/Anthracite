staload "foundation/work_tally.sats"

(* The shaping cache of a sound face: none when the parse refuses the face or goes without one of its
   tables. *)
fun sound_cache(b: !Buf, info: SfntInfo, font: FaceId): Option_vt(NativeShapeCache) = let
    fun tables{n,k:nat} .<n>. (xs: DroppedTables(n), seen: int(k)): int(n + k) =
        case+ xs of
        | ~DroppedNone() => seen
        | ~DroppedTable(_, _, older) => tables(older, seen + 1)

    val () = buf_index_borrow(b)
    val r = native_shape_cache_parse(b, info, font)
    val () = buf_unindex_borrow(b)
in
    case+ r of
    | ~NativeCacheRejected(_) => None_vt()
    | ~NativeCacheAccepted(cache, dropped) =>
        if tables(dropped, 0) = 0 then
            Some_vt(cache)
        else let
            val () = native_shape_cache_dispose(cache)
        in
            None_vt()
        end
end
