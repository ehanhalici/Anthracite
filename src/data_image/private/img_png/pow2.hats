fun pow2_fuel_exhausted(n: int): int = anth_die_int()

fun pow2_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), n: int, acc: int): int =
  if recursion_fuel_available(recfuel) then (
  if n <= 0 then acc else pow2_with_fuel(recfuel - 1, n - 1, imul(acc, 2))
  ) else pow2_fuel_exhausted(n)

fun pow2(n: int): int = pow2_with_fuel(airlock_nat(MAX_REC_FUEL), n, 1)

fun ishl(a: int, n: int): int = imul(a, pow2(n))
fun ishr(a: int, n: int): int = if n <= 0 then a else idiv(a, ishl(1, n))
fun iand(a: int, n: int): int = anth_iand(a, n)

(* The inflate input is an owned copy of the borrowed bytes; a byte outside
   [0, capacity) reads as 0, so a truncated stream ends on its own checks. *)
fun src_byte{c:nat}(src: !BufN(c), p: int): int = let
  val q = airlock_int(p)
in
  if q >= 0 then (if q < bufn_capacity(src) then bufn_get(src, q) else 0) else 0
end

(* The Huffman work table is 4096 words; a word index outside it stops the
   process, as buf_get32 / buf_set32 did. *)
fun tab_get(tab: !BufN(16384), i: int): int = let
  val k = airlock_int(i)
in
  if k >= 0 then (if k < 4096 then bufn_get32(tab, k) else anth_die_int()) else anth_die_int()
end

fun tab_set(tab: !BufN(16384), i: int, v: int): void = let
  val k = airlock_int(i)
in
  if k >= 0 then (if k < 4096 then bufn_set32(tab, k, v) else anth_die_void()) else anth_die_void()
end

#define CLN 0
#define CC 32
#define CS 48
#define LN 80
#define LC 400
#define LS 416
#define DC 704
#define DS 720
#define OFS 760

typedef BitS = @{p= int, nb= int, acc= int, err= Toggle}

fun bzero_fuel_exhausted(b: !BufN(16384), i: int, n: int): void = anth_die_void()

fun bzero_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), b: !BufN(16384), i: int, n: int): void =
  if recursion_fuel_available(recfuel) then (
    if ige(i, n) then ()
    else let
      val () = tab_set(b, i, 0)
    in
      bzero_with_fuel(recfuel - 1, b, iadd(i, 1), n)
    end
  ) else bzero_fuel_exhausted(b, i, n)

fun zero_buffer_range(b: !BufN(16384), i: int, n: int): void = bzero_with_fuel(airlock_nat(MAX_REC_FUEL), b, i, n)

fun bitfill_fuel_exhausted {c:nat}(src: !BufN(c), n: int, st: &BitS >> _): void = anth_die_void()

fun bitfill_with_fuel {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), n: int, st: &BitS >> _): void =
  if recursion_fuel_available(recfuel) then (
    if ige(st.nb, 24) orelse ige(st.p, n) then ()
    else let
      val () = st.acc := iadd(st.acc, ishl(src_byte(src, st.p), st.nb))
      val () = st.nb := iadd(st.nb, 8)
      val () = st.p := iadd(st.p, 1)
    in
      bitfill_with_fuel(recfuel - 1, src, n, st)
    end
  ) else bitfill_fuel_exhausted(src, n, st)

fun bitfill {c:nat}(src: !BufN(c), n: int, st: &BitS >> _): void = bitfill_with_fuel(airlock_nat(MAX_REC_FUEL), src, n, st)

fun read_one_bit {c:nat}(src: !BufN(c), n: int, st: &BitS >> _): int = let
  val () = if ilt(st.nb, 1) then bitfill(src, n, st) else ()
in
  if ilt(st.nb, 1) then let
    val () = st.err := On
  in
    0
  end else let
    val v = iand(st.acc, 1)
    val () = st.acc := ishr(st.acc, 1)
    val () = st.nb := isub(st.nb, 1)
  in
    v
  end
end

fun bitsk_fuel_exhausted {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, k: int, acc: int, i: int): int = anth_die_int()

fun bitsk_with_fuel {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), n: int, st: &BitS >> _, k: int, acc: int, i: int): int =
  if recursion_fuel_available(recfuel) then (
    if ige(i, k) then acc
    else bitsk_with_fuel(recfuel - 1, src, n, st, k, iadd(acc, imul(read_one_bit(src, n, st), ishl(1, i))), iadd(i, 1))
  ) else bitsk_fuel_exhausted(src, n, st, k, acc, i)

fun read_bits_accumulated {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, k: int, acc: int, i: int): int = bitsk_with_fuel(airlock_nat(MAX_REC_FUEL), src, n, st, k, acc, i)

fun read_bits {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, k: int): int =
  read_bits_accumulated(src, n, st, k, 0, 0)

fun bitalign(st: &BitS >> _): void = let
  val () = st.acc := 0
  val () = st.nb := 0
in
end

fun count_lens_fuel_exhausted(tab: !BufN(16384), len0: int, nsym: int, c0: int, s: int): void = anth_die_void()

fun count_lens_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), tab: !BufN(16384), len0: int, nsym: int, c0: int, s: int): void =
  if recursion_fuel_available(recfuel) then (
    if ige(s, nsym) then ()
    else let
      val L = tab_get(tab, iadd(len0, s))
      val () = if igt(L, 0) andalso ilt(L, 16) then tab_set(tab, iadd(c0, L), iadd(tab_get(tab, iadd(c0, L)), 1)) else ()
    in
      count_lens_with_fuel(recfuel - 1, tab, len0, nsym, c0, iadd(s, 1))
    end
  ) else count_lens_fuel_exhausted(tab, len0, nsym, c0, s)

fun count_lens(tab: !BufN(16384), len0: int, nsym: int, c0: int, s: int): void = count_lens_with_fuel(airlock_nat(MAX_REC_FUEL), tab, len0, nsym, c0, s)

fun fill_offs_fuel_exhausted(tab: !BufN(16384), c0: int, len: int): void = anth_die_void()

fun fill_offs_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), tab: !BufN(16384), c0: int, len: int): void =
  if recursion_fuel_available(recfuel) then (
    if ige(len, 15) then ()
    else let
      val () = tab_set(tab, iadd(OFS, iadd(len, 1)), iadd(tab_get(tab, iadd(OFS, len)), tab_get(tab, iadd(c0, len))))
    in
      fill_offs_with_fuel(recfuel - 1, tab, c0, iadd(len, 1))
    end
  ) else fill_offs_fuel_exhausted(tab, c0, len)

fun fill_offs(tab: !BufN(16384), c0: int, len: int): void = fill_offs_with_fuel(airlock_nat(MAX_REC_FUEL), tab, c0, len)

fun place_syms_fuel_exhausted(tab: !BufN(16384), len0: int, nsym: int, s0: int, s: int): void = anth_die_void()

fun place_syms_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), tab: !BufN(16384), len0: int, nsym: int, s0: int, s: int): void =
  if recursion_fuel_available(recfuel) then (
    if ige(s, nsym) then ()
    else let
      val L = tab_get(tab, iadd(len0, s))
      val () =
        if igt(L, 0) andalso ilt(L, 16) then let
          val slot = tab_get(tab, iadd(OFS, L))
          val () = tab_set(tab, iadd(s0, slot), s)
          val () = tab_set(tab, iadd(OFS, L), iadd(slot, 1))
        in
        end else ()
    in
      place_syms_with_fuel(recfuel - 1, tab, len0, nsym, s0, iadd(s, 1))
    end
  ) else place_syms_fuel_exhausted(tab, len0, nsym, s0, s)

fun place_syms(tab: !BufN(16384), len0: int, nsym: int, s0: int, s: int): void = place_syms_with_fuel(airlock_nat(MAX_REC_FUEL), tab, len0, nsym, s0, s)

fun huff_build(tab: !BufN(16384), len0: int, nsym: int, c0: int, s0: int): void = let
  val () = zero_buffer_range(tab, c0, iadd(c0, 16))
  val () = count_lens(tab, len0, nsym, c0, 0)
  val () = zero_buffer_range(tab, OFS, iadd(OFS, 16))
  val () = tab_set(tab, iadd(OFS, 1), 0)
  val () = fill_offs(tab, c0, 1)
in
  place_syms(tab, len0, nsym, s0, 0)
end

fun hdec_go_fuel_exhausted {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), c0: int, s0: int, len: int, code: int, first: int, index: int): int = anth_die_int()

fun hdec_go_with_fuel {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), c0: int, s0: int, len: int, code: int, first: int, index: int): int =
  if recursion_fuel_available(recfuel) then (
    if igt(len, 15) orelse is_on(st.err) then ~1
    else let
      val bit = read_one_bit(src, n, st)
      val code2 = iadd(imul(code, 2), bit)
      val count = tab_get(tab, iadd(c0, len))
      val lim = iadd(first, count)
    in
      if ilt(code2, lim) then tab_get(tab, iadd(s0, iadd(index, isub(code2, first))))
      else hdec_go_with_fuel(recfuel - 1, src, n, st, tab, c0, s0, iadd(len, 1), code2, imul(lim, 2), iadd(index, count))
    end
  ) else hdec_go_fuel_exhausted(src, n, st, tab, c0, s0, len, code, first, index)

fun decode_huffman_code {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), c0: int, s0: int, len: int, code: int, first: int, index: int): int = hdec_go_with_fuel(airlock_nat(MAX_REC_FUEL), src, n, st, tab, c0, s0, len, code, first, index)

fun decode_huffman_symbol {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), c0: int, s0: int): int =
  decode_huffman_code(src, n, st, tab, c0, s0, 1, 0, 0, 0)

fun deflate_length_extra_bits(c: int): int =
  if ilt(c, 265) orelse ieq(c, 285) then 0 else idiv(isub(c, 261), 4)

fun lbase0_fuel_exhausted(e: int): int = anth_die_int()

fun lbase0_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), e: int, acc: int): int =
  if recursion_fuel_available(recfuel) then (
    if ile(e, 1) then iadd(acc, 11) else lbase0_with_fuel(recfuel - 1, isub(e, 1), iadd(acc, ishl(4, isub(e, 1))))
  ) else lbase0_fuel_exhausted(e)

fun lbase0(e: int): int = lbase0_with_fuel(airlock_nat(MAX_REC_FUEL), e, 0)

fun length_of {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, c: int): int =
  if ilt(c, 265) then iadd(3, isub(c, 257))
  else if ieq(c, 285) then 258
  else let
    val e = deflate_length_extra_bits(c)
    val g = isub(c, iadd(265, imul(isub(e, 1), 4)))
    val extra = read_bits(src, n, st, e)
  in
    iadd(iadd(lbase0(e), imul(g, ishl(1, e))), extra)
  end

fun dextra(c: int): int = if ilt(c, 4) then 0 else idiv(isub(c, 2), 2)

fun dbase0_fuel_exhausted(e: int): int = anth_die_int()

fun dbase0_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), e: int, acc: int): int =
  if recursion_fuel_available(recfuel) then (
    if ile(e, 0) then iadd(acc, 1)
    else if ieq(e, 1) then iadd(acc, 5)
    else dbase0_with_fuel(recfuel - 1, isub(e, 1), iadd(acc, ishl(1, e)))
  ) else dbase0_fuel_exhausted(e)
