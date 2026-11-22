#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "search/ix_fold.sats"

fun iand(a: int, n: int): int = anth_iand(a, n)

#include "search/private/ix_words/ix_push32.hats"

fun decode_utf8_2(b0: int, b1: int): int =
  iadd(imul(iand(b0, 31), 64), iand(b1, 63))

fun fold_cp_2(cp: int): int =
  if ieq(cp, 0x0130) orelse ieq(cp, 0x0131) then 105
  else if ige(cp, 0x00C0) andalso ile(cp, 0x00DE) andalso ine(cp, 0x00D7) then iadd(cp, 32)
  else if ige(cp, 0x0100) andalso ile(cp, 0x012E) andalso ieq(iand(cp, 1), 0) then iadd(cp, 1)
  else if ige(cp, 0x0132) andalso ile(cp, 0x0136) andalso ieq(iand(cp, 1), 0) then iadd(cp, 1)
  else if ige(cp, 0x0139) andalso ile(cp, 0x0147) andalso ieq(iand(cp, 1), 1) then iadd(cp, 1)
  else if ige(cp, 0x014A) andalso ile(cp, 0x0176) andalso ieq(iand(cp, 1), 0) then iadd(cp, 1)
  else if ige(cp, 0x015E) andalso ile(cp, 0x0160) andalso ieq(iand(cp, 1), 0) then iadd(cp, 1)
  else if ige(cp, 0x0391) andalso ile(cp, 0x03A9) then iadd(cp, 32)
  else if ige(cp, 0x0410) andalso ile(cp, 0x042F) then iadd(cp, 32)
  else if ige(cp, 0x0400) andalso ile(cp, 0x040F) then iadd(cp, 80)
  else cp

fun push_cp(dst: &Buf >> _, omap: &Buf >> _, orig: int, cp: int): void =
  if ilt(cp, 128) then let
    val () = buf_push(dst, cp)
    val () = ix_push32(omap, orig)
  in
  end else if ilt(cp, 2048) then let
    val b0 = iadd(192, idiv(cp, 64))
    val b1 = iadd(128, iand(cp, 63))
    val () = buf_push(dst, b0)
    val () = ix_push32(omap, orig)
    val () = buf_push(dst, b1)
    val () = ix_push32(omap, orig)
  in
  end else ()

fun push_raw(dst: &Buf >> _, omap: &Buf >> _, orig: int, b: int): void = let
  val () = buf_push(dst, b)
  val () = ix_push32(omap, orig)
in
end

(* The source range is folded from an owned copy indexed by its capacity c: the
   copy holds en bytes (en <= c, checked once), so every read below is proven
   in range. base is the offset of the copy inside the original source; the
   offset map keeps original positions. *)
fun step_copy{c,p,en:nat | p < en; en <= c}(src: !BufN(c), base: int, p: int(p), en: int(en),
  dst: &Buf >> _, omap: &Buf >> _): [q:int | p < q; q <= en] int(q) = let
  val b0 = bufn_get(src, p)
  val orig = iadd(base, p)
in
  if ige(b0, 65) andalso ile(b0, 90) then let
    val () = push_cp(dst, omap, orig, iadd(b0, 32))
  in
    p + 1
  end else if ige(b0, 192) andalso ile(b0, 223) then (
    if p + 1 < en then let
      val b1 = bufn_get(src, p + 1)
    in
      if ige(b1, 128) andalso ile(b1, 191) then let
        val cp = decode_utf8_2(b0, b1)
        val () = push_cp(dst, omap, orig, fold_cp_2(cp))
      in
        p + 2
      end else (push_raw(dst, omap, orig, b0); p + 1)
    end else (push_raw(dst, omap, orig, b0); p + 1)
  ) else (push_raw(dst, omap, orig, b0); p + 1)
end

fun step_doc(d: !Doc, p: int, en: int, dst: &Buf >> _, omap: &Buf >> _): int = let
  val b0 = doc_byte(d, p)
in
  if ige(b0, 65) andalso ile(b0, 90) then let
    val () = push_cp(dst, omap, p, iadd(b0, 32))
  in
    iadd(p, 1)
  end else if ige(b0, 192) andalso ile(b0, 223) andalso ilt(iadd(p, 1), en) then let
    val b1 = doc_byte(d, iadd(p, 1))
  in
    if ige(b1, 128) andalso ile(b1, 191) then let
      val cp = decode_utf8_2(b0, b1)
      val () = push_cp(dst, omap, p, fold_cp_2(cp))
    in
      iadd(p, 2)
    end else (push_raw(dst, omap, p, b0); iadd(p, 1))
  end else (push_raw(dst, omap, p, b0); iadd(p, 1))
end

(* left bounds the bytes still to fold (en - p); every step consumes at least one. *)
fun fold_loop_copy{c,p,en:nat | p <= en; en <= c} .<en-p>. (src: !BufN(c), base: int, p: int(p), en: int(en),
  dst: &Buf >> _, omap: &Buf >> _): void =
  if p < en then let
    val nxt = step_copy(src, base, p, en, dst, omap)
  in
    fold_loop_copy(src, base, nxt, en, dst, omap)
  end else ()

(* [st, en) is checked once against the capacity; a range outside it stops the
   process, as the per-byte accessor did. *)
fun fold_span_open{c:nat}(src: !BufN(c), base: int, st: int, en: int, dst: &Buf >> _, omap: &Buf >> _): void = let
  val s = airlock_int(st)
  val e = airlock_int(en)
in
  if s >= 0 then (if s <= e then (if e <= bufn_capacity(src) then fold_loop_copy(src, base, s, e, dst, omap) else anth_die_void())
    else anth_die_void())
  else anth_die_void()
end

fun fold_loop_doc_left {k:nat} .<k>. (left: int(k), d: !Doc, p: int, en: int, dst: &Buf >> _, omap: &Buf >> _): void =
  if left = 0 then ()
  else if ilt(p, en) then let
    val nxt = step_doc(d, p, en, dst, omap)
  in
    fold_loop_doc_left(left - 1, d, nxt, en, dst, omap)
  end else ()

implement fold_range_buf(src, st, en, dst, omap) = let
  val span = isub(en, st)
in
  if igt(span, 0) then let
    val dneed = iadd(buf_len(dst), imul(span, 2))
    val oneed = iadd(buf_len(omap), imul(span, 8))
    val () = buf_ensure(dst, dneed)
    val () = buf_ensure(omap, oneed)
    var copy = buf_make(span)
    val () = buf_append_at(copy, src, st, span)
    val () = buf_index_var(copy)
    val () = fold_span_open(copy, st, 0, span, dst, omap)
    val () = buf_unindex_var(copy)
  in
    buf_free(copy)
  end else ()
end

implement fold_range_doc(d, st, en, dst, omap) = let
  val span = isub(en, st)
  val () = if igt(span, 0) then let
    val dneed = iadd(buf_len(dst), imul(span, 2))
    val oneed = iadd(buf_len(omap), imul(span, 8))
    val () = buf_ensure(dst, dneed)
    val () = buf_ensure(omap, oneed)
  in
  end else ()
in
  fold_loop_doc_left(airlock_nat(imax(0, isub(en, st))), d, st, en, dst, omap)
end

implement fold_range_bufn(src, st, en, dst, omap) = let
  val span = isub(en, st)
in
  if igt(span, 0) then let
    val dneed = iadd(buf_len(dst), imul(span, 2))
    val oneed = iadd(buf_len(omap), imul(span, 8))
    val () = buf_ensure(dst, dneed)
    val () = buf_ensure(omap, oneed)
  in
    fold_span_open(src, 0, st, en, dst, omap)
  end else ()
end
