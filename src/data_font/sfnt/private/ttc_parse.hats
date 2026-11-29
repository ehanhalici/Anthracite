(* TrueType Collection (TTC) face-0 validation and standalone SFNT extraction. The header
   and directory are read from the indexed image under proven offsets. *)

typedef TtcFace0(m:int) = [d:nat | d + 12 <= m] @{
    dir = int(d),
    floor = int
}

(* Face 0 of a collection of m bytes: its directory offset (room for the 12-byte header
   proven) and the end of the collection header, the floor of its table data. *)
fun ttc_face0{n,m:nat | m <= n}(b: !BufN(n), len: int(m)): Option_vt(TtcFace0(m)) =
    if len < 16 then
        None_vt()
    else if ine(sfnt_u32(b, 0), table_tag("ttcf")) then
        None_vt()
    else let
        val maj = sfnt_u16(b, 4)
        val minv = sfnt_u16(b, 6)
        val nfonts = sfnt_u32(b, 8)
    in
        if not(ieq(maj, 1) orelse ieq(maj, 2))
            orelse ine(minv, 0)
            orelse ile(nfonts, 0)
            orelse igt(nfonts, 4096)
        then
            None_vt()
        else let
            val ends = 12 + 4 * nfonts
            val off = sfnt_u32(b, 12)
        in
            if ends > len then
                None_vt()
            else if off < ends then
                None_vt()
            else if off > len - 12 then
                None_vt()
            else
                Some_vt(@{dir = off, floor = ends})
        end
    end

fun parse_ttc{n,m:nat | m <= n}(b: !BufN(n), len: int(m)): SfntParsed =
    case+ ttc_face0(b, len) of
    | ~None_vt() => InvalidSfnt(SfntDirectory())
    | ~Some_vt(face) => parse_face_at(b, len, face.dir, face.floor)

fun ttc_pad4(n: int): int =
    if ile(n, 0) then
        0
    else
        imul(idiv(iadd(n, 3), 4), 4)

(* The (offset, length) word pair of each record, in record order, and the padded data
   size (~1 when it would leave the signed offset domain). *)
fun ttc_records{n,p,r,i,t,c:nat | p + 16 * r <= n; i + r == t; 8 * t <= c} .<r>. (
    r: int(r),
    b: !BufN(n),
    p: int(p),
    i: int(i),
    count: int(t),
    recs: !BufN(c),
    acc: int
): int =
    if r = 0 then
        acc
    else let
        val off = sfnt_u32(b, p + 8)
        val length = sfnt_u32(b, p + 12)
        val () = bufn_set32(recs, 2 * i, off)
        val () = bufn_set32(recs, 2 * i + 1, length)
        val pad = ttc_pad4(length)
    in
        if ilt(acc, 0) orelse ilt(pad, 0) orelse igt(pad, isub(SIGNED_INT_MAX_VALUE, acc)) then
            ~1
        else
            ttc_records(r - 1, b, p + 16, i + 1, count, recs, iadd(acc, pad))
    end

(* The four bytes are composed in a 4-byte owner (offsets 0..3 proven) and copied in one range. *)
fun ttc_put_be32(b: !Buf, at: int, v: int): void = let
    val tmp = bufn_make(4)
    val () = bufn_set(tmp, 0, anth_iand(idiv(v, 16777216), 255))
    val () = bufn_set(tmp, 1, anth_iand(idiv(v, 65536), 255))
    val () = bufn_set(tmp, 2, anth_iand(idiv(v, 256), 255))
    val () = bufn_set(tmp, 3, anth_iand(v, 255))
    val () = bufn_set_len(tmp, 4)
    val word = buf_index_close(tmp)
    val () = buf_copy_range(b, at, word, 0, 4)
in
    buf_free(word)
end

fun ttc_copy_tables{i,r,t,c:nat | i + r == t; 8 * t <= c} .<r>. (
    r: int(r),
    src: !Buf,
    src_rec: int,
    dst: !Buf,
    dst_rec: int,
    cur_off: int,
    recs: !BufN(c),
    i: int(i),
    count: int(t)
): void =
    if r = 0 then
        ()
    else let
        val orig_off = bufn_get32(recs, 2 * i)
        val orig_len = bufn_get32(recs, 2 * i + 1)
        val () = buf_copy_range(dst, dst_rec, src, src_rec, 16)
        val () = ttc_put_be32(dst, iadd(dst_rec, 8), cur_off)
        val () =
            if igt(orig_len, 0) then
                buf_copy_range(dst, cur_off, src, orig_off, orig_len)
            else
                ()
        val next_off = iadd(cur_off, ttc_pad4(orig_len))
    in
        ttc_copy_tables(
            r - 1,
            src,
            iadd(src_rec, 16),
            dst,
            iadd(dst_rec, 16),
            next_off,
            recs,
            i + 1,
            count
        )
    end

(* The plan of a standalone face 0: directory offset, table count and data size, the
   records read into recs. A size that would overflow the signed offset domain rejects
   the font (logged); checked inputs never reach it. *)
typedef TtcPlan = @{
    dir = int,
    count = [t:nat] int(t),
    data = int
}

datavtype TtcPlanned =
      TtcNone
    | {c:nat} TtcPlanned of (TtcPlan, BufN(c))

fun ttc_plan_at{n,m,d:nat | m <= n; d + 12 <= m}(
    b: !BufN(n),
    len: int(m),
    d: int(d),
    floor: int
): TtcPlanned =
    if not(sfnt_container_valid(sfnt_u32(b, d))) then
        TtcNone()
    else let
        val t = sfnt_u16(b, d + 4)
    in
        if d + 12 + 16 * t > len then
            TtcNone()
        else let
            var dir = dir_empty{m}()
            val scanned = directory_scan(b, len, d, t, floor, dir)
        in
            if not(scanned) then
                TtcNone()
            else let
                val recs = pairs_store(t)
                val data = ttc_records(t, b, d + 12, 0, t, recs, 0)
            in
                TtcPlanned(@{dir = d, count = t, data = data}, recs)
            end
        end
    end

fun ttc_plan{n:nat}(b: !BufN(n)): TtcPlanned = let
    val len = bufn_len(b)
in
    case+ ttc_face0(b, len) of
    | ~None_vt() => TtcNone()
    | ~Some_vt(face) => ttc_plan_at(b, len, face.dir, face.floor)
end

fun ttc_build_standalone{c:nat}(src: !Buf, plan: TtcPlan, recs: !BufN(c)): Option_vt(Buf) = let
    val n = plan.count
    val hdr = 12 + 16 * n
    val data_sz = airlock_int(plan.data)
in
    if data_sz < 0 then let
        val () = println!("event=sfnt_ttc status=rejected reason=table_data_size")
    in
        None_vt()
    end else if hdr > SIGNED_INT_MAX_VALUE - data_sz then let
        val () = println!("event=sfnt_ttc status=rejected reason=standalone_size_overflow")
    in
        None_vt()
    end else if 8 * n > bufn_capacity(recs) then
        None_vt()
    else let
        val out_sz = hdr + data_sz
        var dst = buf_make(out_sz)
        val () = buf_extend(dst, out_sz)
        val () = buf_copy_range(dst, 0, src, plan.dir, 12)
        val () = ttc_copy_tables(n, src, iadd(plan.dir, 12), dst, 12, hdr, recs, 0, n)
    in
        Some_vt(dst)
    end
end

fun ttc_unpack_face0(b: &Buf): Option_vt(Buf) = let
    val () = buf_index_var(b)
    val plan = ttc_plan(b)
    val () = buf_unindex_var(b)
in
    case+ plan of
    | ~TtcNone() => None_vt()
    | ~TtcPlanned(p, recs) => let
            val built = ttc_build_standalone(b, p, recs)
            val () = bufn_free(recs)
        in
            built
        end
end
