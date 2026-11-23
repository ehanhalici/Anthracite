(* Compact Font Format (CFF v1) table validation and INDEX/DICT lookup.
   The font bytes are an indexed owner BufN(c). Every table position is untrusted: it is
   compared once per record against the static limit lim <= c, and the reads inside that
   record are proven by the type checker (a failed comparison rejects, it never aborts). *)

typedef CffIndex = @{ok=bool, count=[n:nat] int(n), off_size=int, arr=int, base=int, next=int}

fun cff_idx_fail(): CffIndex =
  @{ok=false, count=0, off_size=0, arr=0, base=0, next=0}

fun cff_u16 {c,p:nat | p+2 <= c} (b: !BufN(c), p: int(p)): [r:nat | r <= 65535] int(r) =
  bufn_get(b, p) * 256 + bufn_get(b, p + 1)

fun cff_s16 {c,p:nat | p+2 <= c} (b: !BufN(c), p: int(p)): int = let
  val v = cff_u16(b, p)
in
  if ige(v, WORD16_SIGN_BIT) then isub(v, WORD16_MODULUS) else v
end

fun cff_off_acc {c,p,r:nat | p+r <= c} .<r>. (
  rem: int(r), b: !BufN(c), p: int(p), acc: int
): int =
  if rem = 0 then acc
  else cff_off_acc(rem - 1, b, p + 1, iadd(imul(acc, 256), bufn_get(b, p)))

(* An offset record of sz bytes at p: ~1 when it does not lie inside [0, lim). *)
fun cff_read_off {c,lim:nat | lim <= c} (b: !BufN(c), lim: int(lim), p0: int, sz0: int): int = let
  val sz = airlock_int(sz0)
  val p = airlock_int(p0)
in
  if sz < 1 then ~1
  else if sz > 4 then ~1
  else if p < 0 then ~1
  else if p + sz > lim then ~1
  else if sz = 4 then (if igt(bufn_get(b, p), 127) then ~1 else cff_off_acc(sz, b, p, 0))
  else cff_off_acc(sz, b, p, 0)
end

fun cff_offsets_monotonic {c,lim,n:nat | lim <= c} .<n>. (
  rem: int(n), b: !BufN(c), lim: int(lim), p: int, sz: int, prev: int, max_rel: int
): bool =
  if rem = 0 then true
  else let
    val o = cff_read_off(b, lim, p, sz)
  in
    if ilt(o, prev) orelse igt(o, max_rel) then false
    else cff_offsets_monotonic(rem - 1, b, lim, iadd(p, sz), sz, o, max_rel)
  end

fun cff_index_body {c,lim,k:nat | lim <= c} (b: !BufN(c), lim: int(lim), pos0: int, count: int(k)): CffIndex = let
  val pos = airlock_int(pos0)
in
  if pos < 0 then cff_idx_fail()
  else if pos + 3 > lim then cff_idx_fail()
  else let
    val sz = bufn_get(b, pos + 2)
  in
    if ilt(sz, 1) orelse igt(sz, 4) then cff_idx_fail()
    else let
      val arr = iadd(pos, 3)
      val arr_bytes = imul(iadd(count, 1), sz)
    in
      if igt(iadd(arr, arr_bytes), lim) then cff_idx_fail()
      else let
        val base = isub(iadd(arr, arr_bytes), 1)
        val o0 = cff_read_off(b, lim, arr, sz)
        val o_end = cff_read_off(b, lim, iadd(arr, imul(count, sz)), sz)
        val max_rel = isub(lim, base)
      in
        if ine(o0, 1) orelse ilt(o_end, 1) orelse igt(iadd(base, o_end), lim) then cff_idx_fail()
        else if not(cff_offsets_monotonic(count + 1, b, lim, arr, sz, 1, max_rel)) then cff_idx_fail()
        else @{ok=true, count=count, off_size=sz, arr=arr, base=base, next=iadd(base, o_end)}
      end
    end
  end
end

fun cff_index_read {c,lim:nat | lim <= c} (b: !BufN(c), lim: int(lim), pos0: int): CffIndex = let
  val pos = airlock_int(pos0)
in
  if pos < 0 then cff_idx_fail()
  else if pos + 2 > lim then cff_idx_fail()
  else let
    val count = cff_u16(b, pos)
  in
    if ieq(count, 0) then @{ok=true, count=0, off_size=1, arr=iadd(pos, 2), base=iadd(pos, 2), next=iadd(pos, 2)}
    else cff_index_body(b, lim, pos, count)
  end
end

fun cff_index_item_at {c,lim:nat | lim <= c} (b: !BufN(c), lim: int(lim), pos0: int, item: int): SfntOptional = let
  val pos = airlock_int(pos0)
in
  if pos < 0 then NoSfntTable()
  else if pos + 3 > lim then NoSfntTable()
  else if ilt(item, 0) then NoSfntTable()
  else let
    val count = cff_u16(b, pos)
    val sz = bufn_get(b, pos + 2)
  in
    if ige(item, count) orelse ilt(sz, 1) orelse igt(sz, 4) then NoSfntTable()
    else let
      val arr = iadd(pos, 3)
      val arr_bytes = imul(iadd(count, 1), sz)
    in
      if igt(iadd(arr, arr_bytes), lim) then NoSfntTable()
      else let
        val base = isub(iadd(arr, arr_bytes), 1)
        val o0 = cff_read_off(b, lim, iadd(arr, imul(item, sz)), sz)
        val o1 = cff_read_off(b, lim, iadd(arr, imul(iadd(item, 1), sz)), sz)
      in
        if ilt(o0, 1) orelse ilt(o1, o0) orelse igt(iadd(base, o1), lim) then NoSfntTable()
        else HasSfntTable(@{offset=iadd(base, o0), length=isub(o1, o0)})
      end
    end
  end
end

fun cff_signed32 {c,p:nat | p+4 <= c} (b: !BufN(c), p: int(p)): int = let
  val hi = cff_u16(b, p)
  val lo = cff_u16(b, p + 2)
in
  if ilt(hi, 32768) then iadd(imul(hi, WORD16_MODULUS), lo)
  else if ieq(hi, 32768) andalso ieq(lo, 0) then ~2147483647 - 1
  else iadd(imul(isub(hi, WORD16_MODULUS), WORD16_MODULUS), lo)
end

fun cff_nibbles_end {c,p,r:nat | p+r <= c} .<r>. (rem: int(r), b: !BufN(c), p: int(p)): int =
  if rem = 0 then p
  else let
    val byte = bufn_get(b, p)
    val hi = idiv(byte, 16)
    val lo = imod(byte, 16)
  in
    if ieq(hi, 15) orelse ieq(lo, 15) then iadd(p, 1)
    else cff_nibbles_end(rem - 1, b, p + 1)
  end

typedef CffDictVals = @{
  ok=bool, charstrings=int, priv_sz=int, priv_off=int,
  subrs=int, fdarray=int, fdselect=int
}

fun cff_dict_init(): CffDictVals =
  @{ok=true, charstrings= ~1, priv_sz=0, priv_off= ~1, subrs= ~1, fdarray= ~1, fdselect= ~1}

fun cff_dict_apply1(d: CffDictVals, d_op: int, cnt: int, a: int, v: int): CffDictVals =
  if ieq(d_op, 17) andalso ige(cnt, 1) then @{ok=d.ok, charstrings=v, priv_sz=d.priv_sz, priv_off=d.priv_off, subrs=d.subrs, fdarray=d.fdarray, fdselect=d.fdselect}
  else if ieq(d_op, 18) andalso ige(cnt, 2) then @{ok=d.ok, charstrings=d.charstrings, priv_sz=a, priv_off=v, subrs=d.subrs, fdarray=d.fdarray, fdselect=d.fdselect}
  else if ieq(d_op, 19) andalso ige(cnt, 1) then @{ok=d.ok, charstrings=d.charstrings, priv_sz=d.priv_sz, priv_off=d.priv_off, subrs=v, fdarray=d.fdarray, fdselect=d.fdselect}
  else d

fun cff_dict_apply2(d: CffDictVals, op2: int, cnt: int, v: int): CffDictVals =
  if ieq(op2, 36) andalso ige(cnt, 1) then @{ok=d.ok, charstrings=d.charstrings, priv_sz=d.priv_sz, priv_off=d.priv_off, subrs=d.subrs, fdarray=v, fdselect=d.fdselect}
  else if ieq(op2, 37) andalso ige(cnt, 1) then @{ok=d.ok, charstrings=d.charstrings, priv_sz=d.priv_sz, priv_off=d.priv_off, subrs=d.subrs, fdarray=d.fdarray, fdselect=v}
  else d

fun cff_dict_num {c,lim,p:nat | lim <= c; p < lim} (
  b: !BufN(c), lim: int(lim), p: int(p), b0: int, next_p: &int >> _, val_out: &int >> _
): bool =
  if ieq(b0, 28) then (
    if p + 3 > lim then false
    else let val () = next_p := iadd(p, 3) val () = val_out := cff_s16(b, p + 1) in true end
  ) else if ieq(b0, 29) then (
    if p + 5 > lim then false
    else let val () = next_p := iadd(p, 5) val () = val_out := cff_signed32(b, p + 1) in true end
  ) else if ieq(b0, 30) then let
    val np = cff_nibbles_end(lim - (p + 1), b, p + 1)
    val () = next_p := np
    val () = val_out := 0
  in
    true
  end else if ige(b0, 32) andalso ile(b0, 246) then let
    val () = next_p := iadd(p, 1)
    val () = val_out := isub(b0, 139)
  in
    true
  end else if ige(b0, 247) andalso ile(b0, 250) then (
    if p + 2 > lim then false
    else let
      val () = next_p := iadd(p, 2)
      val () = val_out := iadd(iadd(imul(isub(b0, 247), 256), bufn_get(b, p + 1)), 108)
    in true end
  ) else if ige(b0, 251) andalso ile(b0, 254) then (
    if p + 2 > lim then false
    else let
      val () = next_p := iadd(p, 2)
      val () = val_out := isub(isub(0, iadd(imul(isub(b0, 251), 256), bufn_get(b, p + 1))), 108)
    in true end
  ) else false

fun cff_dict_bad(): CffDictVals =
  @{ok=false, charstrings= ~1, priv_sz=0, priv_off= ~1, subrs= ~1, fdarray= ~1, fdselect= ~1}

(* left counts the bytes still unread (p + left = lim); every entry consumes at least one,
   so a step that does not advance within them is a malformed dictionary. *)
fun cff_dict_scan {c,lim,k,p:nat | lim <= c; p+k == lim} .<k, 1>. (
  left: int(k), b: !BufN(c), lim: int(lim), p: int(p), cnt: int, a: int, v: int, acc: CffDictVals
): CffDictVals =
  if left = 0 then acc
  else let
    val b0 = bufn_get(b, p)
  in
    if ile(b0, 21) then (
      if ieq(b0, 12) then (
        if p + 2 > lim then cff_dict_bad()
        else cff_dict_continue(left, b, lim, p, iadd(p, 2), 0, 0, 0, cff_dict_apply2(acc, bufn_get(b, p + 1), cnt, v))
      ) else cff_dict_continue(left, b, lim, p, iadd(p, 1), 0, 0, 0, cff_dict_apply1(acc, b0, cnt, a, v))
    ) else let
      var np: int = p
      var nv: int = 0
    in
      if cff_dict_num(b, lim, p, b0, np, nv) then
        cff_dict_continue(left, b, lim, p, np, iadd(cnt, 1), v, nv, acc)
      else cff_dict_bad()
    end
  end

and cff_dict_continue {c,lim,k,p:nat | lim <= c; p+k == lim; k > 0} .<k, 0>. (
  left: int(k), b: !BufN(c), lim: int(lim), p: int(p), np0: int, cnt: int, a: int, v: int, acc: CffDictVals
): CffDictVals = let
  val np = airlock_int(np0)
in
  if np <= p then cff_dict_bad()
  else if np - p < left then cff_dict_scan(left - (np - p), b, lim, np, cnt, a, v, acc)
  else if np - p = left then acc
  else cff_dict_bad()
end

fun cff_parse_dict {c,lim:nat | lim <= c} (b: !BufN(c), lim: int(lim), span: SfntSpan): CffDictVals = let
  val off = airlock_int(span.offset)
  val len = airlock_int(span.length)
in
  if off < 0 then cff_dict_bad()
  else if len < 0 then cff_dict_bad()
  else if off + len > lim then cff_dict_bad()
  else cff_dict_scan(len, b, off + len, off, 0, 0, 0, cff_dict_init())
end

fun cff_fdselect_valid_fmt3 {c,rp,r:nat | rp + 3*r + 2 <= c} .<r>. (
  rem: int(r), b: !BufN(c), rp: int(rp), first_rec: bool, prev_first: int, glyphs: int, fd_cnt: int
): bool =
  if rem = 0 then ieq(cff_u16(b, rp), glyphs)
  else let
    val first = cff_u16(b, rp)
    val fd = bufn_get(b, rp + 2)
  in
    if ilt(first, prev_first) orelse ige(fd, fd_cnt) then false
    else if first_rec andalso ine(first, 0) then false
    else cff_fdselect_valid_fmt3(rem - 1, b, rp + 3, false, iadd(first, 1), glyphs, fd_cnt)
  end

fun cff_fdselect_valid_fmt0 {c,p,r:nat | p+r <= c} .<r>. (
  rem: int(r), b: !BufN(c), p: int(p), fd_cnt: int
): bool =
  if rem = 0 then true
  else if ige(bufn_get(b, p), fd_cnt) then false
  else cff_fdselect_valid_fmt0(rem - 1, b, p + 1, fd_cnt)

fun cff_fdselect_valid_fmt3_at {c,lim,p:nat | lim <= c; p+3 <= lim} (
  b: !BufN(c), lim: int(lim), p: int(p), glyphs: int, fd_cnt: int
): bool = let
  val nr = airlock_int(cff_u16(b, p + 1))
in
  if nr <= 0 then false
  else if p + 3 + 3*nr + 2 > lim then false
  else cff_fdselect_valid_fmt3(nr, b, p + 3, true, 0, glyphs, fd_cnt)
end

fun cff_fdselect_valid_fmt0_at {c,lim,p:nat | lim <= c; p+1 <= lim} (
  b: !BufN(c), lim: int(lim), p: int(p), glyphs: int, fd_cnt: int
): bool = let
  val g = airlock_int(glyphs)
in
  if g < 0 then false
  else if p + 1 + g > lim then false
  else cff_fdselect_valid_fmt0(g, b, p + 1, fd_cnt)
end

fun cff_fdselect_valid {c,lim:nat | lim <= c} (
  b: !BufN(c), lim: int(lim), fds0: int, glyphs: int, fd_cnt: int
): bool = let
  val fds = airlock_int(fds0)
in
  if fds < 0 then false
  else if fds + 1 > lim then false
  else if ile(fd_cnt, 0) then false
  else let
    val fmt = bufn_get(b, fds)
  in
    if ieq(fmt, 0) then cff_fdselect_valid_fmt0_at(b, lim, fds, glyphs, fd_cnt)
    else if ieq(fmt, 3) then (
      if fds + 3 > lim then false else cff_fdselect_valid_fmt3_at(b, lim, fds, glyphs, fd_cnt)
    ) else false
  end
end

fun cff_priv_lsubr_at {c,lim:nat | lim <= c} (
  b: !BufN(c), lim: int(lim), cff_off: int, psz: int, poff: int
): int =
  if ilt(poff, 0) then ~1
  else if ilt(psz, 0) orelse igt(iadd(iadd(cff_off, poff), psz), lim) then ~2
  else let
    val pabs = iadd(cff_off, poff)
    val pd = cff_parse_dict(b, lim, @{offset=pabs, length=psz})
  in
    if not(pd.ok) then ~2
    else if ilt(pd.subrs, 0) then ~1
    else let
      val sabs = iadd(pabs, pd.subrs)
      val idx = cff_index_read(b, lim, sabs)
    in
      if idx.ok then sabs else ~2
    end
  end

fun cff_fdarray_valid {c,lim,n:nat | lim <= c} .<n>. (
  rem: int(n), b: !BufN(c), lim: int(lim), cff_off: int, fd_pos: int, i: int
): bool =
  if rem = 0 then true
  else case+ cff_index_item_at(b, lim, fd_pos, i) of
    | ~NoSfntTable() => false
    | ~HasSfntTable(span) => let
        val fd = cff_parse_dict(b, lim, span)
      in
        if not(fd.ok) then false
        else if ilt(cff_priv_lsubr_at(b, lim, cff_off, fd.priv_sz, fd.priv_off), ~1) then false
        else cff_fdarray_valid(rem - 1, b, lim, cff_off, fd_pos, iadd(i, 1))
      end

fun cff_ctx_invalid(): SfntCffContext =
  @{valid=false, cff= @{offset=0, length=0}, charstrings= ~1, gsubrs= ~1, lsubrs= ~1, fdarray= ~1, fdselect= ~1}

fun cff_next_index {c,lim:nat | lim <= c} (b: !BufN(c), lim: int(lim), prev: CffIndex): CffIndex =
  if prev.ok then cff_index_read(b, lim, prev.next) else cff_idx_fail()

fun cff_ctx_fonts {c,lim:nat | lim <= c} (
  b: !BufN(c), lim: int(lim), cff: SfntSpan, td: CffDictVals, strs: CffIndex, glyphs_expected: int
): SfntCffContext = let
  val cs_abs = iadd(cff.offset, td.charstrings)
  val cs = cff_index_read(b, lim, cs_abs)
in
  if not(cs.ok) orelse (ige(glyphs_expected, 0) andalso ine(cs.count, glyphs_expected)) then cff_ctx_invalid()
  else if ige(td.fdarray, 0) orelse ige(td.fdselect, 0) then (
    if ilt(td.fdarray, 1) orelse ilt(td.fdselect, 1) then cff_ctx_invalid()
    else let
      val fda_abs = iadd(cff.offset, td.fdarray)
      val fds_abs = iadd(cff.offset, td.fdselect)
      val fda = cff_index_read(b, lim, fda_abs)
      val fda_count = fda.count
    in
      if not(fda.ok) orelse not(cff_fdarray_valid(fda_count, b, lim, cff.offset, fda_abs, 0))
         orelse not(cff_fdselect_valid(b, lim, fds_abs, cs.count, fda.count)) then cff_ctx_invalid()
      else @{valid=true, cff=cff, charstrings=cs_abs, gsubrs=strs.next, lsubrs= ~1, fdarray=fda_abs, fdselect=fds_abs}
    end
  ) else let
    val lsub = cff_priv_lsubr_at(b, lim, cff.offset, td.priv_sz, td.priv_off)
  in
    if ilt(lsub, ~1) then cff_ctx_invalid()
    else @{valid=true, cff=cff, charstrings=cs_abs, gsubrs=strs.next, lsubrs=lsub, fdarray= ~1, fdselect= ~1}
  end
end

fun cff_ctx_tables {c,lim:nat | lim <= c} (
  b: !BufN(c), lim: int(lim), cff: SfntSpan, glyphs_expected: int, hsz: int
): SfntCffContext = let
  val names = cff_index_read(b, lim, iadd(cff.offset, hsz))
  val tops = cff_next_index(b, lim, names)
  val strs = cff_next_index(b, lim, tops)
  val gsubrs = cff_next_index(b, lim, strs)
in
  if not(names.ok) orelse not(tops.ok) orelse not(strs.ok) orelse not(gsubrs.ok)
     orelse ilt(names.count, 1) orelse ine(tops.count, names.count) then cff_ctx_invalid()
  else case+ cff_index_item_at(b, lim, names.next, 0) of
    | ~NoSfntTable() => cff_ctx_invalid()
    | ~HasSfntTable(td_span) => let
        val td = cff_parse_dict(b, lim, td_span)
      in
        if not(td.ok) orelse ilt(td.charstrings, 1) then cff_ctx_invalid()
        else cff_ctx_fonts(b, lim, cff, td, strs, glyphs_expected)
      end
end

fun cff_ctx_header {c,lim:nat | lim <= c} (
  b: !BufN(c), lim: int(lim), cff: SfntSpan, glyphs_expected: int
): SfntCffContext = let
  val off = airlock_int(cff.offset)
in
  if off < 0 then cff_ctx_invalid()
  else if off + 4 > lim then cff_ctx_invalid()
  else let
    val maj = bufn_get(b, off)
    val minv = bufn_get(b, off + 1)
    val hsz = bufn_get(b, off + 2)
  in
    if ine(maj, 1) orelse ine(minv, 0) orelse ilt(hsz, 4) orelse igt(iadd(off, hsz), lim) then cff_ctx_invalid()
    else cff_ctx_tables(b, lim, cff, glyphs_expected, hsz)
  end
end

(* The table end is compared once against the capacity of the font blob. *)
fun cff_build_ctx {c:nat} (b: !BufN(c), cff: SfntSpan, glyphs_expected: int): SfntCffContext = let
  val cend = airlock_int(iadd(cff.offset, cff.length))
in
  if ilt(cff.length, 4) then cff_ctx_invalid()
  else if cend < 0 then cff_ctx_invalid()
  else if cend > bufn_capacity(b) then cff_ctx_invalid()
  else cff_ctx_header(b, cend, cff, glyphs_expected)
end

fun cff_fdselect_lookup_fmt3 {c,lim,p,n:nat | lim <= c} .<n>. (
  rem: int(n), b: !BufN(c), lim: int(lim), p: int(p), lo: int, hi: int, gid: int
): int =
  if rem = 0 then ~1
  else if ige(lo, hi) then ~1
  else let
    val mid = airlock_int(iadd(lo, idiv(isub(hi, lo), 2)))
  in
    if mid < 0 then ~1
    else if p + 3*mid + 5 > lim then ~1
    else let
      val first = cff_u16(b, p + 3*mid)
      val next_first = cff_u16(b, p + 3*mid + 3)
    in
      if ilt(gid, first) then cff_fdselect_lookup_fmt3(rem - 1, b, lim, p, lo, mid, gid)
      else if ige(gid, next_first) then cff_fdselect_lookup_fmt3(rem - 1, b, lim, p, iadd(mid, 1), hi, gid)
      else bufn_get(b, p + 3*mid + 2)
    end
  end

fun cff_fd_for_gid {c,lim:nat | lim <= c} (b: !BufN(c), lim: int(lim), ctx: SfntCffContext, gid0: int): int = let
  val fds = airlock_int(ctx.fdselect)
  val gid = airlock_int(gid0)
in
  if fds < 0 then ~1
  else if gid < 0 then ~1
  else if fds + 1 > lim then ~1
  else let
    val fmt = bufn_get(b, fds)
  in
    if ieq(fmt, 0) then (
      if fds + 1 + gid < lim then bufn_get(b, fds + 1 + gid) else ~1
    ) else if ieq(fmt, 3) then (
      if fds + 3 > lim then ~1
      else let
        val nr = cff_u16(b, fds + 1)
      in
        cff_fdselect_lookup_fmt3(nr + 1, b, lim, fds + 3, 0, nr, gid)
      end
    ) else ~1
  end
end

fun cff_lsubr_pos_for_gid {c,lim:nat | lim <= c} (b: !BufN(c), lim: int(lim), ctx: SfntCffContext, gid: int): int =
  if ilt(ctx.fdarray, 0) then ctx.lsubrs
  else let
    val fdi = cff_fd_for_gid(b, lim, ctx, gid)
  in
    if ilt(fdi, 0) then ~1
    else case+ cff_index_item_at(b, lim, ctx.fdarray, fdi) of
      | ~NoSfntTable() => ~1
      | ~HasSfntTable(span) => let
          val fd = cff_parse_dict(b, lim, span)
        in
          if not(fd.ok) then ~1
          else let val p = cff_priv_lsubr_at(b, lim, ctx.cff.offset, fd.priv_sz, fd.priv_off)
          in if ilt(p, 0) then ~1 else p end
        end
  end

fun cff_index_count {c,lim:nat | lim <= c} (b: !BufN(c), lim: int(lim), pos0: int): [r:nat] int(r) = let
  val pos = airlock_int(pos0)
in
  if pos < 0 then 0
  else if pos + 2 > lim then 0
  else cff_u16(b, pos)
end

(* A context whose table end leaves the font blob is not valid for this blob: it has no glyphs or subroutines. *)
fun cff_glyph_span_n {c:nat} (b: !BufN(c), ctx: SfntCffContext, gid: int): SfntOptional = let
  val cend = airlock_int(iadd(ctx.cff.offset, ctx.cff.length))
in
  if not(ctx.valid) orelse ilt(ctx.charstrings, 0) then NoSfntTable()
  else if cend < 0 then NoSfntTable()
  else if cend > bufn_capacity(b) then NoSfntTable()
  else cff_index_item_at(b, cend, ctx.charstrings, gid)
end

fun cff_gsubr_count_n {c:nat} (b: !BufN(c), ctx: SfntCffContext): [r:nat] int(r) = let
  val cend = airlock_int(iadd(ctx.cff.offset, ctx.cff.length))
in
  if not(ctx.valid) orelse ilt(ctx.gsubrs, 0) then 0
  else if cend < 0 then 0
  else if cend > bufn_capacity(b) then 0
  else cff_index_count(b, cend, ctx.gsubrs)
end

fun cff_gsubr_span_n {c:nat} (b: !BufN(c), ctx: SfntCffContext, idx: int): SfntOptional = let
  val cend = airlock_int(iadd(ctx.cff.offset, ctx.cff.length))
in
  if not(ctx.valid) orelse ilt(ctx.gsubrs, 0) then NoSfntTable()
  else if cend < 0 then NoSfntTable()
  else if cend > bufn_capacity(b) then NoSfntTable()
  else cff_index_item_at(b, cend, ctx.gsubrs, idx)
end

fun cff_lsubr_count_n {c:nat} (b: !BufN(c), ctx: SfntCffContext, gid: int): [r:nat] int(r) = let
  val cend = airlock_int(iadd(ctx.cff.offset, ctx.cff.length))
in
  if not(ctx.valid) then 0
  else if cend < 0 then 0
  else if cend > bufn_capacity(b) then 0
  else let
    val p = cff_lsubr_pos_for_gid(b, cend, ctx, gid)
  in
    if ilt(p, 0) then 0 else cff_index_count(b, cend, p)
  end
end

fun cff_lsubr_span_n {c:nat} (b: !BufN(c), ctx: SfntCffContext, gid: int, idx: int): SfntOptional = let
  val cend = airlock_int(iadd(ctx.cff.offset, ctx.cff.length))
in
  if not(ctx.valid) then NoSfntTable()
  else if cend < 0 then NoSfntTable()
  else if cend > bufn_capacity(b) then NoSfntTable()
  else let
    val p = cff_lsubr_pos_for_gid(b, cend, ctx, gid)
  in
    if ilt(p, 0) then NoSfntTable() else cff_index_item_at(b, cend, p, idx)
  end
end

implement sfnt_cff_context_empty() = cff_ctx_invalid()

implement sfnt_cff_context(b, cff) = let
  val () = buf_index_var(b)
  val r = cff_build_ctx(b, cff, ~1)
  val () = buf_unindex_var(b)
in r end

implement sfnt_cff_subr_bias(count) =
  if ilt(count, 1240) then 107
  else if ilt(count, 33900) then 1131
  else 32768

implement sfnt_cff_glyph_span(b, ctx, gid) = let
  val () = buf_index_var(b)
  val r = cff_glyph_span_n(b, ctx, gid)
  val () = buf_unindex_var(b)
in r end

implement sfnt_cff_gsubr_count(b, ctx) = let
  val () = buf_index_var(b)
  val r = cff_gsubr_count_n(b, ctx)
  val () = buf_unindex_var(b)
in r end

implement sfnt_cff_gsubr_span(b, ctx, idx) = let
  val () = buf_index_var(b)
  val r = cff_gsubr_span_n(b, ctx, idx)
  val () = buf_unindex_var(b)
in r end

implement sfnt_cff_lsubr_count(b, ctx, gid) = let
  val () = buf_index_var(b)
  val r = cff_lsubr_count_n(b, ctx, gid)
  val () = buf_unindex_var(b)
in r end

implement sfnt_cff_lsubr_span(b, ctx, gid, idx) = let
  val () = buf_index_var(b)
  val r = cff_lsubr_span_n(b, ctx, gid, idx)
  val () = buf_unindex_var(b)
in r end
