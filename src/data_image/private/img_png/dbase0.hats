fun dbase0(e: int): int = dbase0_with_fuel(airlock_nat(MAX_REC_FUEL), e, 0)

fun dist_of {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, c: int): int =
  if ilt(c, 4) then iadd(c, 1)
  else let
    val e = dextra(c)
    val g = isub(c, iadd(2, imul(e, 2)))
    val extra = read_bits(src, n, st, e)
  in
    iadd(iadd(dbase0(e), imul(g, ishl(1, e))), extra)
  end

(* A back-reference copies len bytes from dist behind the end of the window.
   The window is grown once (buf_ensure) and viewed once; the reads
   (index < end) and writes (index < end + len) are then proven. *)
fun copy_loop{nd:nat}{b,ln:nat | b + ln <= nd}{d:nat | d <= b}{i:nat | i <= ln} .<ln-i>. (
  dst: !BufN(nd), b: int(b), d: int(d), ln: int(ln), i: int(i)): void =
  if i >= ln then ()
  else let
    val by = bufn_get(dst, b - d + i)
    val () = bufn_set(dst, b + i, by)
  in
    copy_loop(dst, b, d, ln, i + 1)
  end

fun copy_out_bn{nd:nat}(dst: !BufN(nd), b0: int, dist: int, len: int): void = let
  val b = airlock_int(b0)
  val d = airlock_int(dist)
  val ln = airlock_int(len)
in
  if b < 0 then anth_die_void()
  else if ln < 0 then anth_die_void()
  else if d < 0 then anth_die_void()
  else if d > b then anth_die_void()
  else if b + ln > bufn_capacity(dst) then anth_die_void()
  else let
    val () = copy_loop(dst, b, d, ln, 0)
  in
    bufn_set_len(dst, b + ln)
  end
end

fun copy_out(dst: &Buf >> _, dist: int, len: int): void = let
  val b0 = buf_len(dst)
  val () = buf_ensure(dst, iadd(b0, len))
  val () = buf_index_var(dst)
  val () = copy_out_bn(dst, b0, dist, len)
in
  buf_unindex_var(dst)
end

datatype DeflateSym = SymBad | SymEnd | SymLit | SymLen

fun sym_kind(s: int): DeflateSym =
  if ilt(s, 0) then SymBad()
  else if ieq(s, 256) then SymEnd()
  else if ilt(s, 256) then SymLit()
  else SymLen()

fun symloop_fuel_exhausted {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), dst: &Buf >> _): int = anth_die_int()

fun symloop_with_fuel {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), dst: &Buf >> _): int =
  if recursion_fuel_available(recfuel) then (
    if igt(buf_len(dst), 16000000) orelse is_on(st.err) then 0
    else let
      val s = decode_huffman_symbol(src, n, st, tab, LC, LS)
      val k = sym_kind(s)
    in
      case+ k of
      | SymBad() => 0
      | SymEnd() => 1
      | SymLit() => let
          val () = buf_push(dst, s)
        in
          symloop_with_fuel(recfuel - 1, src, n, st, tab, dst)
        end
      | SymLen() => sym_copy(recfuel - 1, src, n, st, tab, dst, s)
    end
  ) else symloop_fuel_exhausted(src, n, st, tab, dst)

and sym_copy {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), dst: &Buf >> _, s: int): int =
  if recursion_fuel_available(recfuel) then let
    val ln = length_of(src, n, st, s)
    val dc = decode_huffman_symbol(src, n, st, tab, DC, DS)
    val dist = dist_of(src, n, st, dc)
  in
    if ile(dist, 0) orelse igt(dist, buf_len(dst)) then 0
    else let
      val () = copy_out(dst, dist, ln)
    in
      symloop_with_fuel(recfuel - 1, src, n, st, tab, dst)
    end
  end else 0

fun symloop {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), dst: &Buf >> _): int = symloop_with_fuel(airlock_nat(MAX_REC_FUEL), src, n, st, tab, dst)

fun set_fixed_fuel_exhausted(tab: !BufN(16384), i: int): void = anth_die_void()

fun set_fixed_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), tab: !BufN(16384), i: int): void =
  if recursion_fuel_available(recfuel) then (
    if ige(i, 288) then ()
    else let
      val L = if ilt(i, 144) then 8 else if ilt(i, 256) then 9 else if ilt(i, 280) then 7 else 8
      val () = tab_set(tab, iadd(LN, i), L)
    in
      set_fixed_with_fuel(recfuel - 1, tab, iadd(i, 1))
    end
  ) else set_fixed_fuel_exhausted(tab, i)

fun set_fixed(tab: !BufN(16384), i: int): void = set_fixed_with_fuel(airlock_nat(MAX_REC_FUEL), tab, i)

fun set_dist5_fuel_exhausted(tab: !BufN(16384), i: int): void = anth_die_void()

fun set_dist5_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), tab: !BufN(16384), i: int): void =
  if recursion_fuel_available(recfuel) then (
    if ige(i, 32) then ()
    else let
      val () = tab_set(tab, iadd(iadd(LN, 288), i), 5)
    in
      set_dist5_with_fuel(recfuel - 1, tab, iadd(i, 1))
    end
  ) else set_dist5_fuel_exhausted(tab, i)

fun set_dist5(tab: !BufN(16384), i: int): void = set_dist5_with_fuel(airlock_nat(MAX_REC_FUEL), tab, i)

fun cl_order(i: int): int =
  if ieq(i, 0) then 16
  else if ieq(i, 1) then 17
  else if ieq(i, 2) then 18
  else if ieq(i, 3) then 0
  else if ieq(i, 4) then 8
  else if ieq(i, 5) then 7
  else if ieq(i, 6) then 9
  else if ieq(i, 7) then 6
  else if ieq(i, 8) then 10
  else if ieq(i, 9) then 5
  else if ieq(i, 10) then 11
  else if ieq(i, 11) then 4
  else if ieq(i, 12) then 12
  else if ieq(i, 13) then 3
  else if ieq(i, 14) then 13
  else if ieq(i, 15) then 2
  else if ieq(i, 16) then 14
  else if ieq(i, 17) then 1
  else 15

fun read_cl_fuel_exhausted {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), ncl: int, i: int): void = anth_die_void()

fun read_cl_with_fuel {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), ncl: int, i: int): void =
  if recursion_fuel_available(recfuel) then (
    if ige(i, ncl) then ()
    else let
      val () = tab_set(tab, iadd(CLN, cl_order(i)), read_bits(src, n, st, 3))
    in
      read_cl_with_fuel(recfuel - 1, src, n, st, tab, ncl, iadd(i, 1))
    end
  ) else read_cl_fuel_exhausted(src, n, st, tab, ncl, i)

fun read_cl {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), ncl: int, i: int): void = read_cl_with_fuel(airlock_nat(MAX_REC_FUEL), src, n, st, tab, ncl, i)

fun fill_rep_fuel_exhausted(tab: !BufN(16384), i: int, nlen: int, rep: int, v: int, k: int): int = anth_die_int()

fun fill_rep_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), tab: !BufN(16384), i: int, nlen: int, rep: int, v: int, k: int): int =
  if recursion_fuel_available(recfuel) then (
    if ige(k, rep) then iadd(i, rep)
    else if ige(iadd(i, k), nlen) then ~1
    else let
      val () = tab_set(tab, iadd(LN, iadd(i, k)), v)
    in
      fill_rep_with_fuel(recfuel - 1, tab, i, nlen, rep, v, iadd(k, 1))
    end
  ) else fill_rep_fuel_exhausted(tab, i, nlen, rep, v, k)

fun fill_rep(tab: !BufN(16384), i: int, nlen: int, rep: int, v: int, k: int): int = fill_rep_with_fuel(airlock_nat(MAX_REC_FUEL), tab, i, nlen, rep, v, k)

datatype LenSym = LenBad | LenDirect | LenCopy | LenZero3 | LenZero11

fun len_sym(s: int): LenSym =
  if ilt(s, 0) then LenBad()
  else if ile(s, 15) then LenDirect()
  else if ieq(s, 16) then LenCopy()
  else if ieq(s, 17) then LenZero3()
  else if ieq(s, 18) then LenZero11()
  else LenBad()

fun read_lens_fuel_exhausted {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), nlen: int, i: int, prev: int): int = anth_die_int()
fun read_lens_code_fuel_exhausted {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), nlen: int, i: int, prev: int, s: int): int = anth_die_int()
fun read_rep_fuel_exhausted {c:nat}(src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), nlen: int, i: int, rep: int, v: int): int = anth_die_int()

fun read_lens_with_fuel {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), nlen: int, i: int, prev: int): int =
  if recursion_fuel_available(recfuel) then (
    if ige(i, nlen) then 1
    else if is_on(st.err) then 0
    else let
      val s = decode_huffman_symbol(src, n, st, tab, CC, CS)
    in
      case+ len_sym(s) of
      | LenBad() => 0
      | LenDirect() => let
          val () = tab_set(tab, iadd(LN, i), s)
        in
          read_lens_with_fuel(recfuel - 1, src, n, st, tab, nlen, iadd(i, 1), s)
        end
      | LenCopy() => read_lens_code(recfuel - 1, src, n, st, tab, nlen, i, prev, s)
      | LenZero3() => read_lens_code(recfuel - 1, src, n, st, tab, nlen, i, prev, s)
      | LenZero11() => read_lens_code(recfuel - 1, src, n, st, tab, nlen, i, prev, s)
    end
  ) else read_lens_fuel_exhausted(src, n, st, tab, nlen, i, prev)

and read_lens_code {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), nlen: int, i: int, prev: int, s: int): int =
  if recursion_fuel_available(recfuel) then (
    case+ len_sym(s) of
    | LenCopy() => let
        val rep = iadd(3, read_bits(src, n, st, 2))
      in
        read_rep(recfuel - 1, src, n, st, tab, nlen, i, rep, prev)
      end
    | LenZero3() => let
        val rep = iadd(3, read_bits(src, n, st, 3))
      in
        read_rep(recfuel - 1, src, n, st, tab, nlen, i, rep, 0)
      end
    | LenZero11() => let
        val rep = iadd(11, read_bits(src, n, st, 7))
      in
        read_rep(recfuel - 1, src, n, st, tab, nlen, i, rep, 0)
      end
    | LenDirect() => 0 | LenBad() => 0
  ) else read_lens_code_fuel_exhausted(src, n, st, tab, nlen, i, prev, s)

and read_rep {c:nat} {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), src: !BufN(c), n: int, st: &BitS >> _, tab: !BufN(16384), nlen: int, i: int, rep: int, v: int): int =
  if recursion_fuel_available(recfuel) then let
    val j = fill_rep(tab, i, nlen, rep, v, 0)
  in
    if ilt(j, 0) then 0 else read_lens_with_fuel(recfuel - 1, src, n, st, tab, nlen, j, v)
  end else read_rep_fuel_exhausted(src, n, st, tab, nlen, i, rep, v)
