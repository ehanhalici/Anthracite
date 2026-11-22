fun read_lens {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), nlen: int, i: int, prev: int): int = read_lens_with_fuel(airlock_nat(MAX_REC_FUEL), src, n, st, tab, nlen, i, prev)

fun decode_dyn {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), dst: &Buf >> _): int = let
  val hlit = iadd(read_bits(src, n, st, 5), 257)
  val hdist = iadd(read_bits(src, n, st, 5), 1)
  val hclen = iadd(read_bits(src, n, st, 4), 4)
  val () = zero_buffer_range(tab, CLN, iadd(CLN, 19))
  val () = read_cl(src, n, st, tab, hclen, 0)
  val () = huff_build(tab, CLN, 19, CC, CS)
  val () = zero_buffer_range(tab, LN, iadd(LN, 320))
  val ok = read_lens(src, n, st, tab, iadd(hlit, hdist), 0, 0)
  val () = huff_build(tab, LN, hlit, LC, LS)
  val () = huff_build(tab, iadd(LN, hlit), hdist, DC, DS)
in
  if ieq(ok, 0) then 0 else symloop(src, n, st, tab, dst)
end

fun decode_fixed {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), dst: &Buf >> _): int = let
  val () = set_fixed(tab, 0)
  val () = set_dist5(tab, 0)
  val () = huff_build(tab, LN, 288, LC, LS)
  val () = huff_build(tab, iadd(LN, 288), 32, DC, DS)
in
  symloop(src, n, st, tab, dst)
end

fun u16 {c:nat}(src: !BufN(c), i: int): int = iadd(src_byte(src, i), ishl(src_byte(src, iadd(i, 1)), 8))

fun stored_cp_fuel_exhausted {c:nat}(src: !BufN(c), dst: &Buf >> _, at: int, ln: int, i: int): void = anth_die_void()

fun stored_cp_with_fuel {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), dst: &Buf >> _, at: int, ln: int, i: int): void =
  if recursion_fuel_available(recfuel) then (
    if ige(i, ln) then ()
    else let
      val () = buf_push(dst, src_byte(src, iadd(at, i)))
    in
      stored_cp_with_fuel(recfuel - 1, src, dst, at, ln, iadd(i, 1))
    end
  ) else stored_cp_fuel_exhausted(src, dst, at, ln, i)

fun stored_cp {c:nat}(src: !BufN(c), dst: &Buf >> _, at: int, ln: int, i: int): void = stored_cp_with_fuel(airlock_nat(MAX_REC_FUEL), src, dst, at, ln, i)

fun decode_stored {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, dst: &Buf >> _): int = let
  val () = bitalign(st)
  val ln = u16(src, st.p)
  val nlen = u16(src, iadd(st.p, 2))
in
  if ine(iand(iadd(ln, nlen), WORD16_MAX_VALUE), WORD16_MAX_VALUE) then 0
  else if igt(iadd(st.p, iadd(ln, 4)), n) then 0
  else let
    val () = stored_cp(src, dst, iadd(st.p, 4), ln, 0)
    val () = st.p := iadd(st.p, iadd(ln, 4))
  in
    1
  end
end

datatype DeflateBlock = BlkStored | BlkFixed | BlkDyn | BlkBad

fun block_of(n: int): DeflateBlock =
  if ieq(n, 0) then BlkStored()
  else if ieq(n, 1) then BlkFixed()
  else if ieq(n, 2) then BlkDyn()
  else BlkBad()

fun blocks_fuel_exhausted {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), dst: &Buf >> _): int = anth_die_int()

fun blocks_with_fuel {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), dst: &Buf >> _): int =
  if recursion_fuel_available(recfuel) then (
    if is_on(st.err) then 0
    else let
      val fin = read_one_bit(src, n, st)
      val ty = block_of(read_bits(src, n, st, 2))
      val ok = case+ ty of
        | BlkStored() => decode_stored(src, n, st, dst)
        | BlkFixed() => decode_fixed(src, n, st, tab, dst)
        | BlkDyn() => decode_dyn(src, n, st, tab, dst)
        | BlkBad() => 0
    in
      if ieq(ok, 0) then 0
      else if ieq(fin, 1) then 1
      else blocks_with_fuel(recfuel - 1, src, n, st, tab, dst)
    end
  ) else blocks_fuel_exhausted(src, n, st, tab, dst)

fun blocks {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), dst: &Buf >> _): int = blocks_with_fuel(airlock_nat(MAX_REC_FUEL), src, n, st, tab, dst)

fun inflate {c:nat}(src: !BufN(c), n: int, dst: &Buf >> _): int = let
  val cmf = src_byte(src, 0)
  val flg = src_byte(src, 1)
  val tab = bufn_make(INFLATE_TAB_INITIAL_BYTES)
  var st: BitS = @{p= 2, nb= 0, acc= 0, err= Off}
  val () = if iand(flg, 32) <> 0 then st.p := iadd(st.p, 4) else ()
  val ok = if ine(iand(cmf, 15), 8) then 0 else blocks(src, n, st, tab, dst)
  val () = bufn_free(tab)
in
  ok
end

fun be32 {c:nat}(src: !BufN(c), i: int): int =
  iadd(ishl(src_byte(src, i), 24), iadd(ishl(src_byte(src, iadd(i, 1)), 16), iadd(ishl(src_byte(src, iadd(i, 2)), 8), src_byte(src, iadd(i, 3)))))

fun four {c:nat}(src: !BufN(c), i: int, a: int, b: int, c: int, d: int): bool =
  ieq(src_byte(src, i), a) andalso ieq(src_byte(src, iadd(i, 1)), b) andalso ieq(src_byte(src, iadd(i, 2)), c) andalso ieq(src_byte(src, iadd(i, 3)), d)

fun paeth(a: int, b: int, c: int): int = let
  val p = isub(iadd(a, b), c)
  val pa = iabs(isub(p, a))
  val pb = iabs(isub(p, b))
  val pc = iabs(isub(p, c))
in
  if ile(pa, pb) andalso ile(pa, pc) then a else if ile(pb, pc) then b else c
end

datatype PngFilt = FiltNone | FiltSub | FiltUp | FiltAvg | FiltPaeth

fun filt_of(n: int): PngFilt =
  if ieq(n, 1) then FiltSub()
  else if ieq(n, 2) then FiltUp()
  else if ieq(n, 3) then FiltAvg()
  else if ieq(n, 4) then FiltPaeth()
  else FiltNone()

fun pred_of(f: PngFilt, left: int, up: int, ul: int): int = case+ f of
  | FiltSub() => left
  | FiltUp() => up
  | FiltAvg() => idiv(iadd(left, up), 2)
  | FiltPaeth() => paeth(left, up, ul)
  | FiltNone() => 0

(* One raw row: ys is its first byte and ys + stride <= nr (checked once per
   row); yu is the row above (hasup) with yu + stride <= nr. The neighbours
   are read exactly as out_at did: left of the row start and above the first
   row read as 0. *)
fun unfilter_px{ci,nr:nat}{ys,stride,yu:nat | ys + stride <= nr; yu + stride <= nr}{x:nat | x <= stride} .<stride-x>. (
  inf: !BufN(ci), raw: !BufN(nr), base: int, ys: int(ys), yu: int(yu), hasup: bool,
  stride: int(stride), bpp: int, f: PngFilt, x: int(x)): void =
  if x >= stride then ()
  else let
    val v = src_byte(inf, iadd(base, x))
    val xb = airlock_int(isub(x, bpp))
    val left = if xb >= 0 then (if xb < stride then bufn_get(raw, ys + xb) else 0) else 0
    val up = if hasup then bufn_get(raw, yu + x) else 0
    val ul = if hasup then (if xb >= 0 then (if xb < stride then bufn_get(raw, yu + xb) else 0) else 0) else 0
    val pred = pred_of(f, left, up, ul)
    val () = bufn_set(raw, ys + x, iand(iadd(v, pred), 255))
  in
    unfilter_px(inf, raw, base, ys, yu, hasup, stride, bpp, f, x + 1)
  end

fun unfilter_row_up{ci,nr:nat}{ys,s:nat | ys + s <= nr}(
  inf: !BufN(ci), raw: !BufN(nr), base: int, ys: int(ys), s: int(s), bpp: int, y: int, f: PngFilt): void =
  if y >= 1 then let
    val yu = airlock_int(imul(isub(y, 1), s))
  in
    if yu >= 0 then
      (if yu + s <= bufn_capacity(raw) then unfilter_px(inf, raw, base, ys, yu, true, s, bpp, f, 0) else anth_die_void())
    else anth_die_void()
  end
  else unfilter_px(inf, raw, base, ys, 0, false, s, bpp, f, 0)

fun unfilter_row{ci,nr:nat}(inf: !BufN(ci), raw: !BufN(nr), base: int, stride: int, bpp: int, y: int, f: int): void = let
  val s = airlock_int(stride)
  val ys = airlock_int(imul(y, stride))
in
  if s < 0 then anth_die_void()
  else if ys < 0 then anth_die_void()
  else if ys + s > bufn_capacity(raw) then anth_die_void()
  else unfilter_row_up(inf, raw, base, ys, s, bpp, y, filt_of(f))
end

fun unfilter_rows_fuel_exhausted {ci:nat}{nr:nat}(inf: !BufN(ci), raw: !BufN(nr), stride: int, bpp: int, h: int, y: int, p: int): int = anth_die_int()

fun unfilter_rows_with_fuel {ci:nat}{nr:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), inf: !BufN(ci), raw: !BufN(nr), stride: int, bpp: int, h: int, y: int, p: int): int =
  if recursion_fuel_available(recfuel) then (
    if ige(y, h) then 1
    else if ige(p, bufn_len(inf)) then 0
    else let
      val f = src_byte(inf, p)
      val () = unfilter_row(inf, raw, iadd(p, 1), stride, bpp, y, f)
    in
      unfilter_rows_with_fuel(recfuel - 1, inf, raw, stride, bpp, h, iadd(y, 1), iadd(p, iadd(stride, 1)))
    end
  ) else unfilter_rows_fuel_exhausted(inf, raw, stride, bpp, h, y, p)

fun unfilter_rows {ci:nat}{nr:nat}(inf: !BufN(ci), raw: !BufN(nr), stride: int, bpp: int, h: int, y: int, p: int): int = unfilter_rows_with_fuel(airlock_nat(MAX_REC_FUEL), inf, raw, stride, bpp, h, y, p)

fun unfilter {ci:nat}{nr:nat}(inf: !BufN(ci), w: int, h: int, bpp: int, raw: !BufN(nr)): int =
  unfilter_rows(inf, raw, imul(w, bpp), bpp, h, 0, 0)

fun append_rgba_pixel(dst: &Buf >> _, r: int, g: int, b: int, a: int): void = let
  val () = buf_push(dst, r)
  val () = buf_push(dst, g)
  val () = buf_push(dst, b)
in
  buf_push(dst, a)
end

datatype PngColor = ColGray | ColRgb | ColGrayA | ColRgba | ColOther

fun color_of(n: int): PngColor =
  if ieq(n, 0) then ColGray()
  else if ieq(n, 2) then ColRgb()
  else if ieq(n, 4) then ColGrayA()
  else if ieq(n, 6) then ColRgba()
  else ColOther()

fun color_bpp(k: PngColor): int = case+ k of
  | ColGray() => 1
  | ColRgb() => 3
  | ColGrayA() => 2
  | ColRgba() => 4
  | ColOther() => 0

fun color_stride(k: PngColor, w: int): int = case+ k of
  | ColGray() => w
  | ColGrayA() => imul(w, 2)
  | ColRgb() => imul(w, 3)
  | ColRgba() => imul(w, 4)
  | ColOther() => imul(w, 4)
