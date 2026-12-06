#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph.sats"
staload "data_font/resources/font_embedded.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

(* Font rendering selftests. *)
staload "data_font/private/font_storage.sats"
staload "data_font/resources/private/font_catalog.sats"

macdef TTC_SAMPLE_REF = "embedded:SGr-Iosevka-Regular"

(* The glyph box [x, x+w) x [y, y+h) lies inside the 1024 x 1024 atlas (checked once by atlas_sum).
   a is the sum of the c cells of this row before the cell c: each cell is a byte, so it is at
   most 255 * c, and a row of at most 1024 cells sums to at most 261120. *)
fun atlas_cols{k,c,x,w,y,a:nat | c + k <= w; x + w <= 1024; y < 1024; a <= 255 * c} .<k>. (
    left: int(k),
    f: !Font,
    c: int(c),
    x: int(x),
    w: int(w),
    row: int(y),
    a: int(a)
): [s:nat | s <= 255 * w] int(s) =
    if left = 0 then
        a
    else
        atlas_cols(left - 1, f, c + 1, x, w, row, a + atlas_get(f, x + c, row))

(* acc is the sum of the r rows before row r: at most 261120 for each of them. *)
fun atlas_sum_rows
    {k,r,x,y,w,h,acc:nat | r + k <= h; x + w <= 1024; y + h <= 1024; acc <= 261120 * r}
    .<k>.
(
    left: int(k),
    f: !Font,
    x: int(x),
    y: int(y),
    w: int(w),
    h: int(h),
    row: int(r),
    acc: int(acc)
): [s:nat | s <= 261120 * h] int(s) =
    if left = 0 then
        acc
    else let
        val acc2 = atlas_cols(w, f, 0, x, w, y + row, 0)
    in
        atlas_sum_rows(left - 1, f, x, y, w, h, row + 1, acc + acc2)
    end

(* The box is parsed once; one that leaves the atlas sums to 0. *)
fun atlas_sum(f: !Font, x0: int, y0: int, w0: int, h0: int): int = let
    val x = airlock_int(x0)
    and y = airlock_int(y0)
    and w = airlock_int(w0)
    and h = airlock_int(h0)
in
    if x < 0 then
        0
    else if y < 0 then
        0
    else if w <= 0 then
        0
    else if h <= 0 then
        0
    else if x >= 1024 then
        0
    else if y >= 1024 then
        0
    else if w > 1024 - x then
        0
    else if h > 1024 - y then
        0
    else
        atlas_sum_rows(h, f, x, y, w, h, 0, 0)
end

fun glyph_ink65(f: !Font, r: !Rend, g: &gmet >> _): int = let
    val () = font_glyph(f, r, 65, g)
in
    atlas_sum(f, g.x0, g.y0, g.bw, g.bh)
end

fun chk_lower{b:nat | b < 256}(b: int(b)): [r:nat | r < 256] int(r) =
    if b < 65 then b else if b > 90 then b else b + 32

(* Both names lie inside the table (o + l <= cn, compared once per pair by the caller),
   so every byte read below is proven; k < l1 and k < l2 hold where a byte is read. The
   answer is the order of the two names ignoring ASCII case: ~1, 0 or 1. *)
fun chk_cmp_ci
    {cn,o1,l1,o2,l2,k:nat | o1 + l1 <= cn; o2 + l2 <= cn; k <= l1; cn <= SZ_MAX}
    .<l1-k>.
(
    b: !BufN(cn),
    o1: int(o1),
    l1: int(l1),
    o2: int(o2),
    l2: int(l2),
    k: int(k)
): [r:int | ~1 <= r; r <= 1] int(r) =
    if k >= l1 then
        (if k >= l2 then 0 else ~1)
    else if k >= l2 then
        1
    else let
        val c1 = chk_lower(bufn_get(b, o1 + k))
        val c2 = chk_lower(bufn_get(b, o2 + k))
    in
        if c1 < c2 then
            ~1
        else if c1 > c2 then
            1
        else
            chk_cmp_ci(b, o1, l1, o2, l2, k + 1)
    end

(* The listing records give the name spans, read from the meta table as words; a span outside
   the names table is a broken listing. A span o + l reaches past the table when o is past it,
   or l is past what is left after o (o + l itself is never formed). *)
fun chk_names_ordered{cn:nat | cn <= SZ_MAX}(
    names: !BufN(cn),
    pno: I32,
    pnl: I32,
    no: I32,
    nl: I32
): bool = let
    val cap = bufn_capacity(names)
in
    if pno < 0 then
        false
    else if pnl < 0 then
        false
    else if no < 0 then
        false
    else if nl < 0 then
        false
    else if pno > cap then
        false
    else if pnl > cap - pno then
        false
    else if no > cap then
        false
    else if nl > cap - no then
        false
    else
        chk_cmp_ci(names, pno, pnl, no, nl, 0) <= 0
end

(* Record i < cnt holds from the invariant i + rem = cnt; 16*cnt <= cm covers its words. *)
fun chk_entries_m
    {n,cn,cm,cnt,i:nat | i + n == cnt; 16 * cnt <= cm; cn <= SZ_MAX; cm <= SZ_MAX}
    .<n>.
(rem: int(n), names: !BufN(cn), meta: !BufN(cm), i: int(i), cnt: int(cnt)): bool =
    if rem = 0 then
        true
    else let
        val pl = bufn_get32(meta, 4 * i + 1)
        val no = bufn_get32(meta, 4 * i + 2)
        val nl = bufn_get32(meta, 4 * i + 3)
        val entry_ok = nl > 0 andalso pl > nl
        val order_ok =
            if i > 0 then let
                val pno = bufn_get32(meta, 4 * (i - 1) + 2)
                val pnl = bufn_get32(meta, 4 * (i - 1) + 3)
            in
                chk_names_ordered(names, pno, pnl, no, nl)
            end else
                true
    in
        if entry_ok andalso order_ok then
            chk_entries_m(rem - 1, names, meta, i + 1, cnt)
        else
            false
    end

(* The listing (possibly empty) is ordered and the default face, when set, is listed. The
   records are checked only when the meta table holds 16 bytes for each: cnt <= cap / 16. *)
fun embedded_records_ok{cn,cm,c:nat | cn <= SZ_MAX; cm <= SZ_MAX}(
    names: !BufN(cn),
    meta: !BufN(cm),
    cnt: int(c)
): bool =
    if cnt <= bufn_capacity(meta) / 16 then
        chk_entries_m(cnt, names, meta, 0, cnt)
    else
        false

fun embedded_entries_ok{c:nat}(names: &Buf >> _, meta: &Buf >> _, c: int(c)): bool = let
    val () = buf_index_var(names)
    val () = buf_index_var(meta)
    val records = embedded_records_ok(names, meta, c)
    val () = buf_unindex_var(meta)
    val () = buf_unindex_var(names)
in
    records
        andalso (ieq(c_strlen(embedded_font_default_ref()), 0)
            orelse ige(embedded_font_find(embedded_font_default_ref()), 0))
end

fun embedded_listing_selftest(): int = let
    var paths = buf_make(1024)
    var names = buf_make(512)
    var meta = buf_make(256)
    var cnt: int = 0
    val () = font_list_embedded(paths, names, meta, cnt)
    val ok = embedded_entries_ok(names, meta, cnt)
    val () = buf_free(paths)
    val () = buf_free(names)
    val () = buf_free(meta)
in
    (if ok then 1 else 0)
end

(* Faces come from the optional fonts/ directory; one that was not embedded has
   nothing to load, and the previous face stays active. *)
fun optional_face_loads(f: !Font, face_ref: string): bool =
    if ilt(embedded_font_find(face_ref), 0) then
        true
    else let
        val use = font_use_face(f, face_ref, None_vt())
    in
        use.used
    end

implement font_selftest(r) = let
    val f = font_open()
    var g: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off}
    val ink = glyph_ink65(f, r, g)
    (* Before any face loads a glyph is an empty cell (no bitmap fallback). *)
    val ok1 = (if ieq(g.bw, 0) andalso ieq(ink, 0) then 1 else 0): int
    val loaded = load_default(f)
    val gid = (if loaded then cmap_gid(f, 65) else 0): int
    val inkA = glyph_ink65(f, r, g)
    val axA = g.ax
    val bwA = g.bw
    val jb_ok = optional_face_loads(f, "embedded:JetBrainsMono-Regular")
    val inkJB = glyph_ink65(f, r, g)
    val sc_ok = optional_face_loads(f, "embedded:SourceCodePro-Regular")
    val tex_dropped =
        (font_tex(f) = u_zero()) orelse ilt(embedded_font_find("embedded:SourceCodePro-Regular"), 0)
    val inkSC = glyph_ink65(f, r, g)
    val () = font_glyph(f, r, 1576, g)
    val ar_ok = (if igt(g.bw, 0) then 1 else 0): int
    val ttc_ok = optional_face_loads(f, TTC_SAMPLE_REF)
    val inkTTC = glyph_ink65(f, r, g)
    val otf_ok = optional_face_loads(f, "embedded:IbmPlexMono-7L4D")
    val inkOTF = glyph_ink65(f, r, g)
    val () = font_free(f)
    val ok4 = embedded_listing_selftest()
    val ok3 = (
        if loaded
            andalso igt(gid, 0)
            andalso igt(axA, 0)
            andalso igt(inkA, 20)
            andalso igt(inkJB, 20)
            andalso igt(inkSC, 20)
            andalso igt(inkTTC, 20)
            andalso igt(inkOTF, 20)
            andalso jb_ok
            andalso sc_ok
            andalso ttc_ok
            andalso otf_ok
            andalso tex_dropped
            andalso ieq(ar_ok, 1)
        then
            1
        else
            0
    ): int
in
    (
        if ieq(ok1, 1) andalso ieq(ok3, 1) andalso ieq(ok4, 1) then
            1
        else
            0
    )
end
