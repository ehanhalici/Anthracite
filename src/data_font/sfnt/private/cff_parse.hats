(* Compact Font Format (CFF v1) table validation and INDEX/DICT lookup.
   The font bytes are an indexed owner BufN(c) and every table lies inside lim <= its image.
   Every table position is a typed integer: a position read from the file is an index of
   unknown value, compared once per record against the static limit (a failed comparison
   rejects, it never aborts), and the reads inside that record are proven by the type checker.
   Sums of two untrusted values are compared in subtraction form, so no sum overflows. *)

(* A parsed INDEX: an unreadable one (valid false) is the empty record, a fact of the type. *)
typedef CffIndex = [v:bool][n,s,a,b,x:nat |
    n <= 65535;
    v || (n == 0 && s == 0 && a == 0 && b == 0 && x == 0)
] @{
    valid = bool(v),
    count = int(n),
    off_size = int(s),
    arr = int(a),
    base = int(b),
    next = int(x)
}

fn cff_idx_fail():<> CffIndex =
    @{valid = false, count = 0, off_size = 0, arr = 0, base = 0, next = 0}

(* A span inside the first lim bytes; an absent one (present false) is the empty span at 0. *)
typedef CffSpanOf(lim:int) = [b:bool][o,l:nat | o + l <= lim; b || (o == 0 && l == 0)] @{
    present = bool(b),
    offset = int(o),
    length = int(l)
}

fn cff_span_none{lim:nat}(lim: int(lim)):<> CffSpanOf(lim) =
    @{present = false, offset = 0, length = 0}

fn cff_s16{c,p:nat | p + 2 <= c; c <= SZ_MAX}(
    b: !BufN(c),
    p: int(p)
):<> [r:int | r >= ~32768; r <= 32767] int(r) = let
    val v = sfnt_u16_at(b, p)
in
    if v >= 32768 then v - 65536 else v
end

(* sz * k for an offset size sz of 1 to 4 bytes: a sum of at most four terms, so it stays linear. *)
fn cff_scaled{s,k:nat | 1 <= s; s <= 4; k <= 65536}(
    sz: int(s),
    k: int(k)
):<> [r:nat | k <= r; r <= 4 * k] int(r) =
    if sz = 1 then
        k
    else if sz = 2 then
        k + k
    else if sz = 3 then
        k + k + k
    else
        k + k + k + k

(* The offset of sz bytes (1 to 3) at p, most significant first: below 2^24. *)
fn cff_off_short{c,p,sz:nat | p + sz <= c; c <= SZ_MAX; 1 <= sz; sz <= 3}(
    b: !BufN(c),
    p: int(p),
    sz: int(sz)
):<> [v:nat | v <= 16777215] int(v) =
    if sz = 1 then
        bufn_get(b, p)
    else if sz = 2 then
        sfnt_u16_at(b, p)
    else
        sfnt_u16_at(b, p) * 256 + bufn_get(b, p + 2)

(* The offset of 4 bytes at p: ~1 when its top bit is set. *)
fn cff_off_long{c,p:nat | p + 4 <= c; c <= SZ_MAX}(
    b: !BufN(c),
    p: int(p)
):<> [v:int | v >= ~1] int(v) = let
    val top = bufn_get(b, p)
in
    if top > 127 then
        ~1
    else
        ((top * 256 + bufn_get(b, p + 1)) * 256 + bufn_get(b, p + 2)) * 256 + bufn_get(b, p + 3)
end

(* An offset record of sz bytes at p: ~1 when it does not lie inside [0, lim) or has the top bit set;
   an answer from 0 up says the record lies inside lim (p + sz <= lim). *)
fn cff_read_off{c,lim,p,sz:nat | lim <= c; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    p: int(p),
    sz: int(sz)
):<> [r:int | r >= ~1; (r < 0 || p + sz <= lim)] int(r) =
    if sz < 1 then
        ~1
    else if sz > 4 then
        ~1
    else if p > lim then
        ~1
    else if sz > lim - p then
        ~1
    else if sz = 4 then
        cff_off_long(b, p)
    else
        cff_off_short(b, p, sz)

fun cff_offsets_monotonic{c,lim,n,p,sz,prev,max_rel:nat | lim <= c; c <= SZ_MAX} .<n>. (
    rem: int(n),
    b: !BufN(c),
    lim: int(lim),
    p: int(p),
    sz: int(sz),
    prev: int(prev),
    max_rel: int(max_rel)
):<> bool =
    if rem = 0 then
        true
    else let
        val o = cff_read_off(b, lim, p, sz)
    in
        if o < prev then
            false
        else if o > max_rel then
            false
        else
            cff_offsets_monotonic(rem - 1, b, lim, p + sz, sz, o, max_rel)
    end

fn cff_index_body{c,lim,k,pos:nat | lim <= c; pos + 3 <= lim; k <= 65535; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    pos: int(pos),
    count: int(k)
):<> CffIndex = let
    val sz = bufn_get(b, pos + 2)
in
    if sz < 1 then
        cff_idx_fail()
    else if sz > 4 then
        cff_idx_fail()
    else let
        val arr = pos + 3
        val arr_bytes = cff_scaled(sz, count + 1)
    in
        if arr_bytes > lim - arr then
            cff_idx_fail()
        else let
            val base = arr + arr_bytes - 1
            val o0 = cff_read_off(b, lim, arr, sz)
            val o_end = cff_read_off(b, lim, arr + cff_scaled(sz, count), sz)
            val max_rel = lim - base
        in
            if o0 != 1 then
                cff_idx_fail()
            else if o_end < 1 then
                cff_idx_fail()
            else if o_end > max_rel then
                cff_idx_fail()
            else if not(cff_offsets_monotonic(count + 1, b, lim, arr, sz, 1, max_rel)) then
                cff_idx_fail()
            else
                @{
                    valid = true,
                    count = count,
                    off_size = sz,
                    arr = arr,
                    base = base,
                    next = base + o_end
                }
        end
    end
end

fn cff_index_read{c,lim:nat | c <= SZ_MAX}{pos:int | lim <= c}(
    b: !BufN(c),
    lim: int(lim),
    pos: int(pos)
):<> CffIndex =
    if pos < 0 then
        cff_idx_fail()
    else if pos > lim then
        cff_idx_fail()
    else if lim - pos < 2 then
        cff_idx_fail()
    else let
        val count = sfnt_u16_at(b, pos)
    in
        if count = 0 then
            @{valid = true, count = 0, off_size = 1, arr = pos + 2, base = pos + 2, next = pos + 2}
        else if lim - pos < 3 then
            cff_idx_fail()
        else
            cff_index_body(b, lim, pos, count)
    end

(* The header of the INDEX at pos inside lim: its count, offset size, offset array and data base
   (the byte before the first item). Read once per lookup; a malformed or absent INDEX reads as
   the empty one (count 0), so it holds no item. The offset array lies inside lim (arr_bytes was
   compared with the bytes left once), the base is at most lim. *)
typedef CffHeadOf(lim:int,k:int) = [s,a,bs:nat | 1 <= s; s <= 4; a <= lim; bs <= lim] @{
    count = int(k),
    off_size = int(s),
    arr = int(a),
    base = int(bs)
}

typedef CffHead(lim:int) = [k:nat | k <= 65535] CffHeadOf(lim, k)

fn cff_head_none{lim:nat}(lim: int(lim)):<> CffHead(lim) =
    @{count = 0, off_size = 1, arr = 0, base = 0}

fn cff_index_head{c,lim:nat | c <= SZ_MAX}{pos:int | lim <= c}(
    b: !BufN(c),
    lim: int(lim),
    pos: int(pos)
):<> CffHead(lim) =
    if pos < 0 then
        cff_head_none(lim)
    else if pos > lim then
        cff_head_none(lim)
    else if lim - pos < 3 then
        cff_head_none(lim)
    else let
        val count = sfnt_u16_at(b, pos)
        val sz = bufn_get(b, pos + 2)
    in
        if sz < 1 then
            cff_head_none(lim)
        else if sz > 4 then
            cff_head_none(lim)
        else let
            val arr = pos + 3
            val arr_bytes = cff_scaled(sz, count + 1)
        in
            if arr_bytes > lim - arr then
                cff_head_none(lim)
            else
                @{count = count, off_size = sz, arr = arr, base = arr + arr_bytes - 1}
        end
    end

(* Item i of an INDEX whose header was read: i < count is the type of the index, so only the two
   offsets of the item are compared (with each other and with the bytes after the base). *)
fn cff_index_item{c,lim,k,i:nat | lim <= c; i < k; k <= 65535; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    h: CffHeadOf(lim, k),
    item: int(i)
):<> CffSpanOf(lim) = let
    val sz = h.off_size
    val o0 = cff_read_off(b, lim, h.arr + cff_scaled(sz, item), sz)
    val o1 = cff_read_off(b, lim, h.arr + cff_scaled(sz, item + 1), sz)
in
    if o0 < 1 then
        cff_span_none(lim)
    else if o1 < o0 then
        cff_span_none(lim)
    else if o1 > lim - h.base then
        cff_span_none(lim)
    else
        @{present = true, offset = h.base + o0, length = o1 - o0}
end

(* Item item of the INDEX at pos, for an index read from outside (a glyph id, a font dict number):
   it is compared with the count once. *)
fn cff_index_item_at{c,lim:nat | c <= SZ_MAX}{pos,item:int | lim <= c; item >= 0}(
    b: !BufN(c),
    lim: int(lim),
    pos: int(pos),
    item: int(item)
):<> CffSpanOf(lim) = let
    val h = cff_index_head(b, lim, pos)
in
    if item < h.count then
        cff_index_item(b, lim, h, item)
    else
        cff_span_none(lim)
end

fn cff_signed32{c,p:nat | p + 4 <= c; c <= SZ_MAX}(b: !BufN(c), p: int(p)):<> [v:int] int(v) = let
    val hi = sfnt_u16_at(b, p)
    val lo = sfnt_u16_at(b, p + 2)
in
    if hi < 32768 then
        hi * 65536 + lo
    else if hi = 32768 && lo = 0 then
        ~2147483647 - 1
    else
        (hi - 65536) * 65536 + lo
end

(* Where a real number ends: past the byte holding the terminating nibble, or at the dictionary end. *)
fun cff_nibbles_end{c,p,r:nat | p + r <= c; c <= SZ_MAX} .<r>. (
    rem: int(r),
    b: !BufN(c),
    p: int(p)
):<> [q:nat | p <= q; q <= p + r] int(q) =
    if rem = 0 then
        p
    else let
        val byte = bufn_get(b, p)
        val hi = byte / 16
        val lo = byte - 16 * hi
    in
        if hi = 15 then
            p + 1
        else if lo = 15 then
            p + 1
        else
            cff_nibbles_end(rem - 1, b, p + 1)
    end

(* The operands read so far (~1: no entry yet): the state of the dictionary scan. matrix is where the
   operands of the FontMatrix entry start. *)
typedef CffDictState = [cs,ps,po,sb,fa,fs,fm:int] @{
    charstrings = int(cs),
    priv_sz = int(ps),
    priv_off = int(po),
    subrs = int(sb),
    fdarray = int(fa),
    fdselect = int(fs),
    matrix = int(fm)
}

(* A dictionary read: a malformed one (valid false) has no entry at all, a fact of the type. *)
typedef CffDictVals = [v:bool][cs,ps,po,sb,fa,fs,fm:int |
    v || (cs == ~1 && ps == 0 && po == ~1 && sb == ~1 && fa == ~1 && fs == ~1 && fm == ~1)
] @{
    valid = bool(v),
    charstrings = int(cs),
    priv_sz = int(ps),
    priv_off = int(po),
    subrs = int(sb),
    fdarray = int(fa),
    fdselect = int(fs),
    matrix = int(fm)
}

fn cff_dict_init():<> CffDictState =
    @{
        charstrings = ~1,
        priv_sz = 0,
        priv_off = ~1,
        subrs = ~1,
        fdarray = ~1,
        fdselect = ~1,
        matrix = ~1
    }

fn cff_dict_apply1{o:nat}{cnt:nat}{a,v:int}(
    d: CffDictState,
    d_op: int(o),
    cnt: int(cnt),
    a: int(a),
    v: int(v)
):<> CffDictState =
    if d_op = 17 && cnt >= 1 then
        @{
            charstrings = v,
            priv_sz = d.priv_sz,
            priv_off = d.priv_off,
            subrs = d.subrs,
            fdarray = d.fdarray,
            fdselect = d.fdselect,
            matrix = d.matrix
        }
    else if d_op = 18 && cnt >= 2 then
        @{
            charstrings = d.charstrings,
            priv_sz = a,
            priv_off = v,
            subrs = d.subrs,
            fdarray = d.fdarray,
            fdselect = d.fdselect,
            matrix = d.matrix
        }
    else if d_op = 19 && cnt >= 1 then
        @{
            charstrings = d.charstrings,
            priv_sz = d.priv_sz,
            priv_off = d.priv_off,
            subrs = v,
            fdarray = d.fdarray,
            fdselect = d.fdselect,
            matrix = d.matrix
        }
    else
        d

(* v is the last operand of the entry, entry where its first one starts. *)
fn cff_dict_apply2{o:nat}{cnt:nat}{v,e:int}(
    d: CffDictState,
    op2: int(o),
    cnt: int(cnt),
    v: int(v),
    entry: int(e)
):<> CffDictState =
    if op2 = 36 && cnt >= 1 then
        @{
            charstrings = d.charstrings,
            priv_sz = d.priv_sz,
            priv_off = d.priv_off,
            subrs = d.subrs,
            fdarray = v,
            fdselect = d.fdselect,
            matrix = d.matrix
        }
    else if op2 = 37 && cnt >= 1 then
        @{
            charstrings = d.charstrings,
            priv_sz = d.priv_sz,
            priv_off = d.priv_off,
            subrs = d.subrs,
            fdarray = d.fdarray,
            fdselect = v,
            matrix = d.matrix
        }
    else if op2 = 7 && cnt >= 6 then
        @{
            charstrings = d.charstrings,
            priv_sz = d.priv_sz,
            priv_off = d.priv_off,
            subrs = d.subrs,
            fdarray = d.fdarray,
            fdselect = d.fdselect,
            matrix = entry
        }
    else
        d

(* The operand at p (p < lim) of a dictionary ending at lim: it ends at q, past p and inside the
   dictionary; an operand whose bytes leave the dictionary (valid false) has value 0 and q is then
   the next byte. *)
typedef Ix = [v:int] int(v)

typedef CffNumOf(p:int,lim:int) = [b:bool][q,v:int | p < q; q <= lim; b || v == 0] @{
    valid = bool(b),
    at = int(q),
    value = int(v)
}

fn cff_num_bad{p,lim:nat | p < lim; lim <= SZ_MAX}(p: int(p), lim: int(lim)):<> CffNumOf(p, lim) =
    @{valid = false, at = p + 1, value = 0}

fn cff_num_s16{c,lim,p:nat | lim <= c; p + 3 <= lim; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    p: int(p)
):<> CffNumOf(p, lim) = let
    val v = cff_s16(b, p + 1)
in
    @{valid = true, at = p + 3, value = v}
end

fn cff_num_s32{c,lim,p:nat | lim <= c; p + 5 <= lim; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    p: int(p)
):<> CffNumOf(p, lim) = let
    val v = cff_signed32(b, p + 1)
in
    @{valid = true, at = p + 5, value = v}
end

fn cff_num_real{c,lim,p:nat | lim <= c; p < lim; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    p: int(p)
):<> CffNumOf(p, lim) = let
    val q = cff_nibbles_end(lim - (p + 1), b, p + 1)
in
    @{valid = true, at = q, value = 0}
end

(* The two-byte operand of first byte 247 to 254: 247 to 250 add 108 to the 256-scaled byte, 251 to
   254 negate it. *)
fn cff_num_pair{c,lim,p,b0:nat | lim <= c; p < lim; c <= SZ_MAX; 247 <= b0; b0 <= 254}(
    b: !BufN(c),
    lim: int(lim),
    p: int(p),
    b0: int(b0)
):<> CffNumOf(p, lim) =
    if lim - p < 2 then
        cff_num_bad(p, lim)
    else let
        val low = bufn_get(b, p + 1)
    in
        if b0 <= 250 then
            @{valid = true, at = p + 2, value = (b0 - 247) * 256 + low + 108}
        else
            @{valid = true, at = p + 2, value = 0 - ((b0 - 251) * 256 + low) - 108}
    end

fn cff_dict_num{c,lim,p,b0:nat | lim <= c; p < lim; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    p: int(p),
    b0: int(b0)
):<> CffNumOf(p, lim) =
    if b0 = 28 then (
        if lim - p < 3 then
            cff_num_bad(p, lim)
        else
            cff_num_s16(b, lim, p)
    ) else if b0 = 29 then (
        if lim - p < 5 then
            cff_num_bad(p, lim)
        else
            cff_num_s32(b, lim, p)
    ) else if b0 = 30 then
        cff_num_real(b, lim, p)
    else if b0 >= 32 && b0 <= 246 then
        @{valid = true, at = p + 1, value = b0 - 139}
    else if b0 < 247 then
        cff_num_bad(p, lim)
    else if b0 <= 254 then
        cff_num_pair(b, lim, p, b0)
    else
        cff_num_bad(p, lim)

fn cff_dict_bad():<> CffDictVals =
    @{
        valid = false,
        charstrings = ~1,
        priv_sz = 0,
        priv_off = ~1,
        subrs = ~1,
        fdarray = ~1,
        fdselect = ~1,
        matrix = ~1
    }

(* left counts the bytes still unread (p + left = lim); every entry consumes at least one,
   so the scan ends, and an entry that leaves the dictionary makes it malformed. *)
fn cff_dict_done(d: CffDictState):<> CffDictVals =
    @{
        valid = true,
        charstrings = d.charstrings,
        priv_sz = d.priv_sz,
        priv_off = d.priv_off,
        subrs = d.subrs,
        fdarray = d.fdarray,
        fdselect = d.fdselect,
        matrix = d.matrix
    }

(* entry is where the operands of the entry being read start: past the operator before it. *)
fun cff_dict_scan{c,lim,k,p,n:nat | lim <= c; p + k == lim; c <= SZ_MAX; n <= p} .<k>. (
    left: int(k),
    b: !BufN(c),
    lim: int(lim),
    p: int(p),
    cnt: int(n),
    a: [a:int] int(a),
    v: [v:int] int(v),
    entry: [e:int] int(e),
    acc: CffDictState
):<> CffDictVals =
    if left = 0 then
        cff_dict_done(acc)
    else let
        val b0 = bufn_get(b, p)
    in
        if b0 <= 21 then (
            if b0 = 12 then (
                if left < 2 then
                    cff_dict_bad()
                else
                    cff_dict_scan(
                        left - 2,
                        b,
                        lim,
                        p + 2,
                        0,
                        0,
                        0,
                        p + 2,
                        cff_dict_apply2(acc, bufn_get(b, p + 1), cnt, v, entry)
                    )
            ) else
                cff_dict_scan(
                    left - 1,
                    b,
                    lim,
                    p + 1,
                    0,
                    0,
                    0,
                    p + 1,
                    cff_dict_apply1(acc, b0, cnt, a, v)
                )
        ) else let
            val step = cff_dict_num(b, lim, p, b0)
        in
            if step.valid then
                cff_dict_scan(lim - step.at, b, lim, step.at, cnt + 1, v, step.value, entry, acc)
            else
                cff_dict_bad()
        end
    end

fn cff_parse_dict{c,lim,o,l:nat | lim <= c; o + l <= lim; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    off: int(o),
    len: int(l)
):<> CffDictVals = cff_dict_scan(len, b, off + len, off, 0, 0, 0, off, cff_dict_init())

fun cff_fdselect_valid_fmt3{c,rp,r:nat | rp + 3 * r + 2 <= c; c <= SZ_MAX} .<r>. (
    rem: int(r),
    b: !BufN(c),
    rp: int(rp),
    prev_first: natLte(65536),
    glyphs: Nat,
    fd_cnt: Nat
):<1> bool =
    if rem = 0 then
        sfnt_u16_at(b, rp) = glyphs
    else let
        val first = sfnt_u16_at(b, rp)
        val fd = bufn_get(b, rp + 2)
    in
        if first < prev_first orelse fd >= fd_cnt then
            false
        else
            cff_fdselect_valid_fmt3(rem - 1, b, rp + 3, first + 1, glyphs, fd_cnt)
    end

fun cff_fdselect_valid_fmt0{c,p,r:nat | p + r <= c; c <= SZ_MAX} .<r>. (
    rem: int(r),
    b: !BufN(c),
    p: int(p),
    fd_cnt: Nat
):<1> bool =
    if rem = 0 then
        true
    else if bufn_get(b, p) >= fd_cnt then
        false
    else
        cff_fdselect_valid_fmt0(rem - 1, b, p + 1, fd_cnt)

fn cff_fdselect_valid_fmt3_at{c,lim,p:nat | lim <= c; p + 3 <= lim; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    p: int(p),
    glyphs: Nat,
    fd_cnt: Nat
):<1> bool = let
    val nr = sfnt_u16_at(b, p + 1)
in
    if nr <= 0 then
        false
    else if lim - (p + 3) < 3 * nr + 2 then
        false
    else if sfnt_u16_at(b, p + 3) != 0 then
        false (* the first range starts at glyph 0 *)
    else
        cff_fdselect_valid_fmt3(nr, b, p + 3, 0, glyphs, fd_cnt)
end

fn cff_fdselect_valid{c,lim,g:nat | c <= SZ_MAX}{fds:int | lim <= c}(
    b: !BufN(c),
    lim: int(lim),
    fds: int(fds),
    glyphs: int(g),
    fd_cnt: Nat
):<1> bool =
    if fds < 0 then
        false
    else if fds >= lim then
        false
    else if fd_cnt <= 0 then
        false
    else let
        val fmt = bufn_get(b, fds)
    in
        if fmt = 0 then (
            if glyphs > lim - (fds + 1) then
                false
            else
                cff_fdselect_valid_fmt0(glyphs, b, fds + 1, fd_cnt)
        ) else if fmt = 3 then (
            if lim - fds < 3 then
                false
            else
                cff_fdselect_valid_fmt3_at(b, lim, fds, glyphs, fd_cnt)
        ) else
            false
    end

(* The private dictionary of a font dictionary: its subroutine INDEX position (absolute), ~1 when it
   has none and ~2 when the private dictionary or the INDEX is malformed. cff_off lies inside lim. *)
fn cff_priv_lsubr_at{c,lim:nat | c <= SZ_MAX}{co,psz,poff:int | lim <= c; co >= 0; co <= lim}(
    b: !BufN(c),
    lim: int(lim),
    cff_off: int(co),
    psz: int(psz),
    poff: int(poff)
):<> [r:int | r >= ~2] int(r) =
    if poff < 0 then
        ~1
    else if psz < 0 then
        ~2
    else if poff > lim - cff_off then
        ~2
    else let
        val pabs = cff_off + poff
    in
        if psz > lim - pabs then
            ~2
        else let
            val pd = cff_parse_dict(b, lim, pabs, psz)
        in
            if not(pd.valid) then
                ~2
            else if pd.subrs < 0 then
                ~1
            else if pd.subrs > lim - pabs then
                ~2
            else let
                val sabs = pabs + pd.subrs
                val idx = cff_index_read(b, lim, sabs)
            in
                if idx.valid then sabs else ~2
            end
        end
    end

fun cff_fdarray_valid{c,lim,co,n,i:nat | lim <= c; co <= lim; c <= SZ_MAX; i + n <= 65535} .<n>. (
    rem: int(n),
    b: !BufN(c),
    lim: int(lim),
    cff_off: int(co),
    fd_pos: [p:int] int(p),
    i: int(i)
):<> bool =
    if rem = 0 then
        true
    else let
        val item = cff_index_item_at(b, lim, fd_pos, i)
    in
        if not(item.present) then
            false
        else let
            val fd = cff_parse_dict(b, lim, item.offset, item.length)
        in
            if not(fd.valid) then
                false
            else if cff_priv_lsubr_at(b, lim, cff_off, fd.priv_sz, fd.priv_off) < ~1 then
                false
            else
                cff_fdarray_valid(rem - 1, b, lim, cff_off, fd_pos, i + 1)
        end
    end

fn cff_ctx_invalid():<> SfntCffContext =
    @{
        valid = false,
        cff = @{offset = 0, length = 0},
        charstrings = ~1,
        gsubrs = ~1,
        lsubrs = ~1,
        fdarray = ~1,
        fdselect = ~1
    }

fn cff_next_index{c,lim:nat | lim <= c; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    prev: CffIndex
):<> CffIndex =
    if prev.valid then
        cff_index_read(b, lim, prev.next)
    else
        cff_idx_fail()

(* cff.offset + v for a dictionary offset v: ~1 when v is negative or past the end of the table's image. *)
fn cff_abs{lim,co,v:int | co >= 0; co <= lim; lim <= SZ_MAX}(
    lim: int(lim),
    co: int(co),
    v: int(v)
):<> [r:int | r >= ~1] int(r) =
    if v < 0 then
        ~1
    else if v > lim - co then
        ~1
    else
        co + v

(* The glyph count the charstrings must match: the maxp count while the face is parsed, ~1 once that
   check was made. *)
typedef CffGlyphsExpected = [g:int | ~1 <= g; g <= 65535] int(g)

fn cff_ctx_fonts{c,lim,co,cl:nat | lim <= c; co + cl <= lim; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    cff: @{offset = int(co), length = int(cl)},
    td: CffDictVals,
    strs: CffIndex,
    glyphs_expected: CffGlyphsExpected
):<1> SfntCffContext = let
    val cs_abs = cff_abs(lim, cff.offset, td.charstrings)
    val cs = cff_index_read(b, lim, cs_abs)
in
    if not(cs.valid) orelse (glyphs_expected >= 0 andalso cs.count <> glyphs_expected) then
        cff_ctx_invalid()
    else if td.fdarray >= 0 || td.fdselect >= 0 then (
        if td.fdarray < 1 then
            cff_ctx_invalid()
        else if td.fdselect < 1 then
            cff_ctx_invalid()
        else let
            val fda_abs = cff_abs(lim, cff.offset, td.fdarray)
            val fds_abs = cff_abs(lim, cff.offset, td.fdselect)
            val fda = cff_index_read(b, lim, fda_abs)
        in
            if not(fda.valid)
                orelse not(cff_fdarray_valid(fda.count, b, lim, cff.offset, fda_abs, 0))
                orelse not(cff_fdselect_valid(b, lim, fds_abs, cs.count, fda.count))
            then
                cff_ctx_invalid()
            else
                @{
                    valid = true,
                    cff = cff,
                    charstrings = cs_abs,
                    gsubrs = strs.next,
                    lsubrs = ~1,
                    fdarray = fda_abs,
                    fdselect = fds_abs
                }
        end
    ) else let
        val lsub = cff_priv_lsubr_at(b, lim, cff.offset, td.priv_sz, td.priv_off)
    in
        if lsub < ~1 then
            cff_ctx_invalid()
        else
            @{
                valid = true,
                cff = cff,
                charstrings = cs_abs,
                gsubrs = strs.next,
                lsubrs = lsub,
                fdarray = ~1,
                fdselect = ~1
            }
    end
end

fn cff_ctx_tables{c,lim,co,cl,hsz:nat | lim <= c; co + cl <= lim; hsz <= lim - co; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    cff: @{offset = int(co), length = int(cl)},
    glyphs_expected: CffGlyphsExpected,
    hsz: int(hsz)
):<1> SfntCffContext = let
    val names = cff_index_read(b, lim, cff.offset + hsz)
    val tops = cff_next_index(b, lim, names)
    val strs = cff_next_index(b, lim, tops)
    val gsubrs = cff_next_index(b, lim, strs)
in
    if not(names.valid)
        orelse not(tops.valid)
        orelse not(strs.valid)
        orelse not(gsubrs.valid)
        orelse names.count < 1
        orelse tops.count != names.count
    then
        cff_ctx_invalid()
    else let
        val td_span = cff_index_item_at(b, lim, names.next, 0)
    in
        if not(td_span.present) then
            cff_ctx_invalid()
        else let
            val td = cff_parse_dict(b, lim, td_span.offset, td_span.length)
        in
            if not(td.valid) then
                cff_ctx_invalid()
            else if td.charstrings < 1 then
                cff_ctx_invalid()
            else
                cff_ctx_fonts(b, lim, cff, td, strs, glyphs_expected)
        end
    end
end

fn cff_ctx_header{c,lim,co,cl:nat | lim <= c; co + cl <= lim; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    cff: @{offset = int(co), length = int(cl)},
    glyphs_expected: CffGlyphsExpected
):<1> SfntCffContext = let
    val off = cff.offset
in
    if lim - off < 4 then
        cff_ctx_invalid()
    else let
        val maj = bufn_get(b, off)
        val minv = bufn_get(b, off + 1)
        val hsz = bufn_get(b, off + 2)
    in
        if maj != 1 then
            cff_ctx_invalid()
        else if minv != 0 then
            cff_ctx_invalid()
        else if hsz < 4 then
            cff_ctx_invalid()
        else if hsz > lim - off then
            cff_ctx_invalid()
        else
            cff_ctx_tables(b, lim, cff, glyphs_expected, hsz)
    end
end

(* The context of a table inside the first len bytes of the font blob. *)
fn cff_build_ctx{c,len,co,cl:nat | len <= c; co + cl <= len; c <= SZ_MAX}(
    b: !BufN(c),
    len: int(len),
    cff: @{offset = int(co), length = int(cl)},
    glyphs_expected: CffGlyphsExpected
):<1> SfntCffContext =
    if cff.length < 4 then
        cff_ctx_invalid()
    else
        cff_ctx_header(b, cff.offset + cff.length, cff, glyphs_expected)

(* The last glyph of the range is found by halving: the record count of the range is the measure.
   The records lie inside lim (p + 3*nr + 2 <= lim: the last one's next first-glyph word too). *)
fun cff_fdselect_lookup_fmt3
    {c,lim,p,nr,lo,hi:nat | lim <= c; p + 3 * nr + 2 <= lim; lo <= hi; hi <= nr; c <= SZ_MAX}
    .<hi-lo>.
(
    b: !BufN(c),
    lim: int(lim),
    p: int(p),
    nr: int(nr),
    lo: int(lo),
    hi: int(hi),
    gid: Nat
):<1> [r:int | r >= ~1] int(r) =
    if lo >= hi then
        ~1
    else let
        val mid = lo + (hi - lo) / 2
        val first = sfnt_u16(b, p + 3 * mid)
        val next_first = sfnt_u16(b, p + 3 * mid + 3)
    in
        if gid < first then
            cff_fdselect_lookup_fmt3(b, lim, p, nr, lo, mid, gid)
        else if gid >= next_first then
            cff_fdselect_lookup_fmt3(b, lim, p, nr, mid + 1, hi, gid)
        else
            bufn_get(b, p + 3 * mid + 2)
    end

fn cff_fd_for_gid{c,lim:nat | c <= SZ_MAX}{fds,g:int | lim <= c; g >= 0}(
    b: !BufN(c),
    lim: int(lim),
    fds: int(fds),
    gid: int(g)
):<1> [r:int | r >= ~1] int(r) =
    if fds < 0 then
        ~1
    else if fds >= lim then
        ~1
    else let
        val fmt = bufn_get(b, fds)
    in
        if fmt = 0 then (
            if gid < lim - (fds + 1) then
                bufn_get(b, fds + 1 + gid)
            else
                ~1
        ) else if fmt = 3 then (
            if lim - fds < 3 then
                ~1
            else let
                val nr = sfnt_u16_at(b, fds + 1)
            in
                if lim - (fds + 3) < 3 * nr + 2 then
                    ~1
                else
                    cff_fdselect_lookup_fmt3(b, lim, fds + 3, nr, 0, nr, gid)
            end
        ) else
            ~1
    end

(* The font dictionary of a glyph of a CID face (the empty span when FDSelect names none). *)
fn cff_fd_span{c,lim:nat | c <= SZ_MAX}{g:int | lim <= c; g >= 0}(
    b: !BufN(c),
    lim: int(lim),
    ctx: SfntCffContext,
    gid: int(g)
):<1> CffSpanOf(lim) = let
    val fdi = cff_fd_for_gid(b, lim, ctx.fdselect, gid)
in
    if fdi < 0 then
        cff_span_none(lim)
    else
        cff_index_item_at(b, lim, ctx.fdarray, fdi)
end

fn cff_lsubr_pos_for_gid{c,lim:nat | c <= SZ_MAX}{g:int | lim <= c; g >= 0}(
    b: !BufN(c),
    lim: int(lim),
    ctx: SfntCffContext,
    gid: int(g)
):<1> [r:int] int(r) =
    if ctx.fdarray < 0 then
        ctx.lsubrs
    else let
        val item = cff_fd_span(b, lim, ctx, gid)
    in
        if not(item.present) then
            ~1
        else let
            val fd = cff_parse_dict(b, lim, item.offset, item.length)
        in
            if not(fd.valid) then
                ~1
            else if ctx.cff.offset < 0 then
                ~1
            else if ctx.cff.offset > lim then
                ~1
            else let
                val p = cff_priv_lsubr_at(b, lim, ctx.cff.offset, fd.priv_sz, fd.priv_off)
            in
                if p < 0 then ~1 else p
            end
        end
    end

(* The end of the context's table, valid only when the table lies inside the first len bytes
   (the image the query reads): a context built on other bytes has no glyphs or subroutines. *)
typedef CffLimitOf(len:int) = [b:bool][l:nat | l <= len; b || l == 0] @{
    valid = bool(b),
    lim = int(l)
}

fn cff_limit_none{len:nat}():<> CffLimitOf(len) = @{valid = false, lim = 0}

fn cff_ctx_limit{len:nat | len <= SZ_MAX}(len: int(len), ctx: SfntCffContext):<> CffLimitOf(len) =
    if not(ctx.valid) then
        cff_limit_none{len}()
    else if ctx.cff.offset < 0 then
        cff_limit_none{len}()
    else if ctx.cff.length < 0 then
        cff_limit_none{len}()
    else if ctx.cff.offset > len then
        cff_limit_none{len}()
    else if ctx.cff.length > len - ctx.cff.offset then
        cff_limit_none{len}()
    else
        @{valid = true, lim = ctx.cff.offset + ctx.cff.length}

fn cff_slot_of{len,lim:nat | lim <= len}(
    len: int(len),
    lim: int(lim),
    s: CffSpanOf(lim)
):<> SfntWindowSlot = @{present = s.present, image = len, offset = s.offset, length = s.length}

fn cff_slot_none{len:nat}(len: int(len)):<> SfntWindowSlot =
    @{present = false, image = len, offset = 0, length = 0}

fn cff_glyph_window_n{c,g:nat | c <= SZ_MAX}(
    b: !BufN(c),
    ctx: SfntCffContext,
    gid: int(g)
):<> SfntWindowSlot = let
    val len = bufn_len(b)
    val e = cff_ctx_limit(len, ctx)
in
    if not(e.valid) then
        cff_slot_none(len)
    else if ctx.charstrings < 0 then
        cff_slot_none(len)
    else
        cff_slot_of(len, e.lim, cff_index_item_at(b, e.lim, ctx.charstrings, gid))
end

(* The subroutine bias of the Type 2 specification for an INDEX of count subroutines. *)
fn cff_subr_bias{k:nat}(count: int(k)):<> [r:int | r >= 107; r <= 32768] int(r) =
    if count < 1240 then
        107
    else if count < 33900 then
        1131
    else
        32768

(* The subroutines of one glyph: the context is bound to the image once (its limit) and, in a CID
   face, the glyph's font dict is found through FDSelect once; the calls then only read INDEX
   headers and items. *)
fn cff_glyph_subrs_n{c,g:nat | c <= SZ_MAX}(
    b: !BufN(c),
    ctx: SfntCffContext,
    gid: int(g)
):<1> SfntCffSubrs = let
    val len = bufn_len(b)
    val e = cff_ctx_limit(len, ctx)
in
    if not(e.valid) then
        @{image = len, lim = 0, globals = ~1, locals = ~1}
    else let
        val lsub = cff_lsubr_pos_for_gid(b, e.lim, ctx, gid)
    in
        @{image = len, lim = e.lim, globals = ctx.gsubrs, locals = lsub}
    end
end

fn cff_matrix_none{n:nat}(len: int(n)):<> SfntCffMatrixSlot =
    @{present = false, image = len, offset = 0, length = 0}

(* The FontMatrix entry of the dictionary in the span d, from its first operand to the end of the
   dictionary; absent when the dictionary has none. *)
fn cff_matrix_slot{c,lim,n:nat | lim <= c; lim <= n; c <= SZ_MAX}(
    b: !BufN(c),
    lim: int(lim),
    len: int(n),
    d: CffSpanOf(lim)
):<> SfntCffMatrixSlot = let
    val at = (cff_parse_dict(b, lim, d.offset, d.length)).matrix
    val finish = d.offset + d.length
in
    if at < 0 then
        cff_matrix_none(len)
    else if at > finish then
        cff_matrix_none(len)
    else
        @{present = true, image = len, offset = at, length = finish - at}
end

(* The top dictionary: the first item of the INDEX behind the header and the name INDEX. *)
fn cff_top_span{c,lim:nat | lim <= c; c <= SZ_MAX}{co:int}(
    b: !BufN(c),
    lim: int(lim),
    cff_off: int(co)
):<> CffSpanOf(lim) =
    if cff_off < 0 then
        cff_span_none(lim)
    else if cff_off > lim then
        cff_span_none(lim)
    else if lim - cff_off < 4 then
        cff_span_none(lim)
    else let
        val names = cff_index_read(b, lim, cff_off + bufn_get(b, cff_off + 2))
    in
        cff_index_item_at(b, lim, names.next, 0)
    end

fn cff_glyph_matrices_n{c,g:nat | c <= SZ_MAX}(
    b: !BufN(c),
    ctx: SfntCffContext,
    gid: int(g)
):<1> SfntCffMatrices = let
    val len = bufn_len(b)
    val e = cff_ctx_limit(len, ctx)
    val top = cff_matrix_slot(b, e.lim, len, cff_top_span(b, e.lim, ctx.cff.offset))
in
    if ctx.fdarray < 0 then
        @{top = top, keying = CffNameKeyed(), sub = cff_matrix_none(len)}
    else
        @{
            top = top,
            keying = CffCidKeyed(),
            sub = cff_matrix_slot(b, e.lim, len, cff_fd_span(b, e.lim, ctx, gid))
        }
end

(* The subroutine an operand names in the INDEX at pos: the header is read once, the bias added,
   and the biased index compared with the count once; the item read takes it as i < count. *)
fn cff_subr_item{c,lim:nat | c <= SZ_MAX}{pos,i:int | lim <= c}(
    b: !BufN(c),
    lim: int(lim),
    pos: int(pos),
    operand: int(i)
):<> CffSpanOf(lim) = let
    val h = cff_index_head(b, lim, pos)
    val bias = cff_subr_bias(h.count)
in
    if operand < ~bias then
        cff_span_none(lim)
    else if operand >= h.count - bias then
        cff_span_none(lim)
    else
        cff_index_item(b, lim, h, operand + bias)
end

(* The glyph's subroutines are bound to the bytes by one comparison of the image length (subrs
   found over other bytes find nothing). *)
fn cff_subr_window_n{c,n,l:nat | c <= SZ_MAX}{pos,i:int | l <= n}(
    b: !BufN(c),
    image: int(n),
    lim: int(l),
    pos: int(pos),
    operand: int(i)
):<> SfntWindowSlot = let
    val len = bufn_len(b)
in
    if image != len then
        cff_slot_none(len)
    else
        cff_slot_of(len, lim, cff_subr_item(b, lim, pos, operand))
end

(* The operand is bound to the bytes by one comparison of the image length, like a subroutine. *)
fn cff_operand_n{c,n,o,l,p:nat | c <= SZ_MAX; o + l <= n; p < l}(
    b: !BufN(c),
    image: int(n),
    offset: int(o),
    length: int(l),
    p: int(p)
):<> SfntCffOperandOf(p, l) =
    if image != bufn_len(b) then
        @{next = length - (length - p - 1), value = 0}
    else let
        val at = offset + p
        val step = cff_dict_num(b, offset + length, at, bufn_get(b, at))
    in
        @{next = step.at - offset, value = step.value}
    end

implement sfnt_cff_context_empty() = cff_ctx_invalid()

(* The table of the face is bound to the blob (one length comparison): a face of other bytes has
   the empty table, hence no context. *)
implement sfnt_cff_context(b, info) = let
    val () = buf_index_var(b)
    val len = bufn_len(b)
    val bound = sfnt_info_bind(info, len)
    val r = cff_build_ctx(b, len, bound.cff, ~1)
    val () = buf_unindex_var(b)
in
    r
end

implement sfnt_cff_glyph_window(b, ctx, gid) = let
    val () = buf_index_var(b)
    val r = cff_glyph_window_n(b, ctx, gid)
    val () = buf_unindex_var(b)
in
    r
end

implement sfnt_cff_glyph_subrs(b, ctx, gid) = let
    val () = buf_index_var(b)
    val r = cff_glyph_subrs_n(b, ctx, gid)
    val () = buf_unindex_var(b)
in
    r
end

implement sfnt_cff_glyph_matrices(b, ctx, gid) = let
    val () = buf_index_var(b)
    val r = cff_glyph_matrices_n(b, ctx, gid)
    val () = buf_unindex_var(b)
in
    r
end

implement sfnt_cff_operand(b, image, offset, length, p) = let
    val () = buf_index_var(b)
    val r = cff_operand_n(b, image, offset, length, p)
    val () = buf_unindex_var(b)
in
    r
end

implement sfnt_cff_gsubr(b, subrs, operand) = let
    val () = buf_index_var(b)
    val r = cff_subr_window_n(b, subrs.image, subrs.lim, subrs.globals, operand)
    val () = buf_unindex_var(b)
in
    r
end

implement sfnt_cff_lsubr(b, subrs, operand) = let
    val () = buf_index_var(b)
    val r = cff_subr_window_n(b, subrs.image, subrs.lim, subrs.locals, operand)
    val () = buf_unindex_var(b)
in
    r
end
