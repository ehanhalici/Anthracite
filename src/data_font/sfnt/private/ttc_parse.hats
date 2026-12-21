(* TrueType Collection (TTC) face-0 validation and standalone SFNT extraction. The header
   and directory are read from the indexed image under proven offsets. *)

typedef TtcFace0(m:int) = [d:nat | d + 12 <= m] @{
    dir = int(d),
    floor = Nat
}

(* Face 0 of a collection of m bytes: its directory offset (room for the 12-byte header
   proven) and the end of the collection header, the floor of its table data. *)
fn ttc_face0{n,m:nat | m <= n; n <= SZ_MAX}(b: !BufN(n), len: int(m)):<1> Option_vt(TtcFace0(m)) =
    if len < 16 then
        None_vt()
    else if ine(sfnt_u32_at(b, 0), table_tag('t', 't', 'c', 'f')) then
        None_vt()
    else let
        val maj = sfnt_u16_at(b, 4)
        val minv = sfnt_u16_at(b, 6)
        val nfonts = sfnt_u32_at(b, 8)
    in
        if not(ieq(maj, 1) orelse ieq(maj, 2)) orelse ine(minv, 0) then
            None_vt()
        else if nfonts <= 0 then
            None_vt()
        else if nfonts > 4096 then
            None_vt()
        else let
            val ends = 12 + 4 * nfonts
            val off = sfnt_u32_at(b, 12)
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

fn parse_ttc{n,m:nat | m <= n; m <= SZ_MAX; n <= SZ_MAX}(b: !BufN(n), len: int(m)):<1> SfntParsed =
    case+ ttc_face0(b, len) of
    | ~None_vt() => InvalidSfnt(SfntDirectory())
    | ~Some_vt(face) => parse_face_at(b, len, face.dir, face.floor)

(* A table length padded to the 4-byte alignment of the standalone image. *)
fn ttc_pad4{n:nat | n <= SZ_MAX}(n: int(n)):<> [p:nat | n <= p; p <= n + 3] int(p) = let
    val r = n % 4
in
    if r = 0 then n else n + (4 - r)
end

(* The size of the standalone image, from the header size a over the records left: the padded
   table lengths added up. ~1: a table length outside the image (the directory scan
   proved every span, so only a damaged collection reaches it); ~2: the size would pass the
   product bound SZ_MAX. *)
typedef TtcSizeFrom(a:int) = [s:int | ~2 <= s; s <= SZ_MAX; s < 0 || a <= s] int(s)

fun ttc_sizes{n,p,r,a:nat | p + 16 * r <= n; n <= SZ_MAX; a <= SZ_MAX} .<r>. (
    r: int(r),
    b: !BufN(n),
    p: int(p),
    a: int(a)
):<> TtcSizeFrom(a) =
    if r = 0 then
        a
    else let
        val length = sfnt_u32_at(b, p + 12)
        val len = bufn_len(b)
    in
        if length < 0 then
            ~1
        else if length > len then
            ~1
        else let
            val pad = ttc_pad4(length)
        in
            if pad > SZ_MAX_VALUE - a then
                ~2
            else
                ttc_sizes(r - 1, b, p + 16, a + pad)
        end
    end

(* The four bytes of a word, most significant first (v < 2^30). *)
fn ttc_put_be32{s,at:nat | at + 4 <= s; s <= SZ_MAX}(
    dst: !BufN(s),
    at: int(at),
    v: Sz
):<!wrt> void = let
    val () = bufn_set(dst, at, (v / 16777216) % 256)
    val () = bufn_set(dst, at + 1, (v / 65536) % 256)
    val () = bufn_set(dst, at + 2, (v / 256) % 256)
    val () = bufn_set(dst, at + 3, v % 256)
in
end

(* The tables of the records left, copied to cur, cur + pad ...: each span is proven inside the
   image and each placement inside the standalone image of size bytes before it is written. A
   record that does not prove (the scan accepted every span) is refused: false. *)
fun ttc_copy_tables
    {n,s,p,q,cur,r:nat | p + 16 * r <= n; q + 16 * r <= s; cur <= s; n <= SZ_MAX; s <= SZ_MAX}
    .<r>.
(
    r: int(r),
    src: !BufN(n),
    p: int(p),
    dst: !BufN(s),
    q: int(q),
    cur: int(cur),
    size: int(s)
):<1> bool =
    if r = 0 then
        true
    else let
        val off = sfnt_u32_at(src, p + 8)
        val length = sfnt_u32_at(src, p + 12)
        val len = bufn_len(src)
    in
        if off < 0 then
            false
        else if off > len then
            false
        else if length < 0 then
            false
        else if length > len - off then
            false
        else let
            val pad = ttc_pad4(length)
        in
            if pad > size - cur then
                false
            else let
                val () = bufn_copy(dst, q, src, p, 16)
                val () = ttc_put_be32(dst, q + 8, cur)
                val () =
                    if length > 0 then
                        bufn_copy(dst, cur, src, off, length)
                    else
                        ()
            in
                ttc_copy_tables(r - 1, src, p + 16, dst, q + 16, cur + pad, size)
            end
        end
    end

(* The plan of a standalone face 0: the directory offset, the table count and the size of the
   standalone image (header and padded tables, at most SZ_MAX). The size and the count are
   facts of the type that the copy relies on. *)
typedef TtcPlanOf(n:int,t:int) = [d,s:nat | d + 12 + 16 * t <= n; 12 + 16 * t <= s; s <= SZ_MAX] @{
    dir = int(d),
    count = int(t),
    size = int(s)
}

(* A collection whose face 0 does not plan is data: TtcTableDataSize and TtcStandaloneOverflow
   say why (the shell logs them), TtcNone is a font that is no collection or invalid. *)
datavtype TtcPlanned(n:int) =
      TtcNone(n)
    | TtcTableDataSize(n)
    | TtcStandaloneOverflow(n)
    | {t:nat} TtcPlanned(n) of TtcPlanOf(n, t)

fn ttc_plan_at{n,m,d:nat | m <= n; n <= SZ_MAX; d + 12 <= m}(
    b: !BufN(n),
    len: int(m),
    d: int(d),
    floor: Nat
):<1> TtcPlanned(n) =
    if not(sfnt_container_valid(sfnt_u32_at(b, d))) then
        TtcNone()
    else let
        val t = sfnt_u16_at(b, d + 4)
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
                val size = ttc_sizes(t, b, d + 12, 12 + 16 * t)
            in
                if size >= 0 then
                    TtcPlanned(@{dir = d, count = t, size = size})
                else if size = ~1 then
                    TtcTableDataSize()
                else
                    TtcStandaloneOverflow()
            end
        end
    end

fn ttc_plan{n:nat | n <= SZ_MAX}(b: !BufN(n)):<1> TtcPlanned(n) = let
    val len = bufn_len(b)
in
    case+ ttc_face0(b, len) of
    | ~None_vt() => TtcNone()
    | ~Some_vt(face) => ttc_plan_at(b, len, face.dir, face.floor)
end

(* The standalone image: the 12-byte header and the t records of face 0 copied from the
   collection with each offset word replaced by where its table now starts, then the tables. *)
fn ttc_build_standalone{n,t:nat | n <= SZ_MAX}(
    src: !BufN(n),
    plan: TtcPlanOf(n, t)
):<1> Option_vt(Buf) = let
    val dst = bufn_make(plan.size)
    val () = bufn_copy(dst, 0, src, plan.dir, 12)
    val () = bufn_set_len(dst, plan.size)
    val copied =
        ttc_copy_tables(plan.count, src, plan.dir + 12, dst, 12, 12 + 16 * plan.count, plan.size)
in
    if copied then
        Some_vt(buf_index_close(dst))
    else let
        val () = bufn_free(dst)
    in
        None_vt()
    end
end

fn ttc_unpack_indexed{n:nat | n <= SZ_MAX}(b: !BufN(n), note: &SfntNote):<1> Option_vt(Buf) =
    case+ ttc_plan(b) of
    | ~TtcNone() => None_vt()
    | ~TtcTableDataSize() => let
            val () = note := SfntNoteTtcTableDataSize()
        in
            None_vt()
        end
    | ~TtcStandaloneOverflow() => let
            val () = note := SfntNoteTtcStandaloneOverflow()
        in
            None_vt()
        end
    | ~TtcPlanned(plan) => ttc_build_standalone(b, plan)

fn ttc_unpack_face0(b: &Buf, note: &SfntNote):<1> Option_vt(Buf) = let
    val () = buf_index_var(b)
    val built = ttc_unpack_indexed(b, note)
    val () = buf_unindex_var(b)
in
    built
end
