staload "os/fs_buf.sats"
fun doc_buf_push_range_m{nD1,tD1:nat} {i:nat}{e:int | i <= e; e <= tD1} .<e - i>. (d: !DocOf(nD1, tD1), i: int(i), e: int(e), dst: &Buf >> _): void =
  if i < e then let
    val () = buf_push(dst, doc_byte_at(d, i))
  in
    doc_buf_push_range_m(d, i + 1, e, dst)
  end else ()

fun doc_buf_push_range{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, en: int, dst: &Buf >> _): void = let
  val si = airlock_int(i)
  val se = airlock_int(en)
  val tl = doc_text_len(d)
in
  if si >= 0 then (if si <= se then (if se <= tl then doc_buf_push_range_m(d, si, se, dst)
    else if si <= tl then doc_buf_push_range_m(d, si, tl, dst) else ()) else ()) else ()
end

(* An index outside the nodes names no node: the destination stays empty. *)
fun take_path_at{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix), dst: &Buf >> _): void = let
  val kd = doc_find_child(d, i, KLinkDest)
  val kw = (if ilt(kd, 0) then doc_find_child(d, i, KWikiTarget) else ~1)
  val target = (if ige(kd, 0) then kd else kw)
in
  case+ node_ix(doc_node_count(d), target) of
  | ~Some_vt(x) => doc_buf_push_range(d, doc_node_start_at(d, x), doc_node_end_at(d, x), dst)
  | ~None_vt() => take_path_run(d, ScanSeek(), doc_node_start_at(d, i), doc_node_end_at(d, i), dst)
end

implement take_path(d, i, dst) = let
  val () = buffer_clear(dst)
in
  case+ node_ix(doc_node_count(d), i) of
  | ~Some_vt(x) => take_path_at(d, x, dst)
  | ~None_vt() => ()
end

fun take_anchor_at{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix), dst: &Buf >> _): void = let
  val kb = doc_find_child(d, i, KWikiBlock)
  val kh = (if ilt(kb, 0) then doc_find_child(d, i, KWikiHeading) else ~1)
  val target = (if ige(kb, 0) then kb else kh)
in
  case+ node_ix(doc_node_count(d), target) of
  | ~Some_vt(x) => let
      val cs0 = doc_node_start_at(d, x)
      val ce = doc_node_end_at(d, x)
      val cs = (if ilt(cs0, ce) andalso doc_byte_is(d, cs0, CHAR_HASH) then iadd(cs0, 1) else cs0)
    in
      doc_buf_push_range(d, cs, ce, dst)
    end
  | ~None_vt() => ()
end

implement take_anchor(d, i, dst) = let
  val () = buffer_clear(dst)
in
  case+ node_ix(doc_node_count(d), i) of
  | ~Some_vt(x) => take_anchor_at(d, x, dst)
  | ~None_vt() => ()
end

implement resolve_path(vault, rel, dst) = vault_resolve(vault, rel, dst)

implement with_md(path, dst) = let
  val () = buffer_clear(dst)
  val () = buffer_append_range(dst, path, 0, buf_len(path))
in
  buffer_append_string_if(dst, toggle_of(not(ends(path, ".md") orelse is_image_path(path))), ".md")
end

fun count_nl_m {i,n:int | i <= n} .<n - i>. (b: !Buf, capn: int, i: int(i), n: int(n), k: int): int =
  if i < n then (
    if ige(k, capn) then k
    else count_nl_m(b, capn, i + 1, n, (if buf_byte_is(b, i, CHAR_LF) then iadd(k, 1) else k))
  ) else k

fun count_nl(b: !Buf, capn: int, i: int, k: int): int = let
  val si = airlock_int(i)
  val sn = airlock_int(buf_len(b))
in
  if si <= sn then count_nl_m(b, capn, si, sn, k) else k
end

(* Bytes read into b: 0 after a rejected descriptor or a failed read, both logged. *)
implement read_available_file_bytes(b, fd, sz) =
  if fd < 0 then let
    val () = println! ("event=file_read status=rejected reason=bad_descriptor fd=", fd)
  in 0 end
  else let
    val n = airlock_int(fs_read_buf(fd, b, sz))
  in
    if n >= 0 then n
    else let val () = println! ("event=file_read status=failed reason=read_error fd=", fd) in 0 end
  end

fun file_lines(path: !Buf, capn: int): int = let
  val p = buffer_c_string(path)
  val sz = fs_size(p)
in
  if sz <= 0 orelse sz > 50000000 then 0
  else let
    val fd = fs_open_read(p)
    var b: Buf = buf_make(iadd(sz, 1))
    val n = read_available_file_bytes(b, fd, sz)
    val () = if fd >= 0 then fs_close(fd) else ()
    val fitted = buf_set_len_checked(b, if igt(n, 0) then n else 0)
    val k = if fitted then count_nl(b, capn, 0, 1)
      else let val () = println!("event=file_lines status=failed reason=length_outside_capacity") in 0 end
    val () = buf_free(b)
  in
    k
  end
end

fun load_tex(path: !Buf, r: !Rend, w: &int >> _, h: &int >> _): uint = let
  val im = img_open()
  val p = buffer_c_string(path)
  val ok = img_load(im, p)
  (* a failed load is logged by img_load; an upload that yields no texture is logged here *)
  val uploaded = if ieq(ok, 1) then img_upload(im, r) else 0u
  val tex = if ieq(ok, 1) andalso not(texture_is_valid(uploaded)) then let
      val () = println! ("event=image_upload status=failed reason=no_texture")
    in uploaded end else uploaded
  val () = w := image_width(im)
  val () = h := image_height(im)
  val () = img_free(im)
in
  tex
end


fun ensure_tex_miss(c: &Cache >> _, path: !Buf, r: !Rend, w: &int >> _, h: &int >> _): uint = let
  val t = load_tex(path, r, w, h)
  val owned = buffer_clone(path)
  val () = c := cache_put(c, owned, t, w, h)
in
  t
end

fun ensure_tex(c: &Cache >> _, path: !Buf, r: !Rend, w: &int >> _, h: &int >> _): uint = let
  var tex: uint = 0u
  var iw: int = 0
  var ih: int = 0
  var hit: Toggle = Off
  val c2 = cache_lookup(c, path, tex, iw, ih, hit)
  val () = c := c2
in
  if is_on(hit) then let
    val () = w := iw
    val () = h := ih
  in
    tex
  end else ensure_tex_miss(c, path, r, w, h)
end


fun skip_spaces_m{nD1,tD1:nat} {p:nat}{e:int | p <= e; e <= tD1} .<e - p>. (d: !DocOf(nD1, tD1), p: int(p), e: int(e)): int =
  if p < e then let
    val c = doc_byte_at(d, p)
  in
    if ieq(c, 32) orelse ieq(c, 9) then skip_spaces_m(d, p + 1, e)
    else p
  end else e

fun skip_spaces{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int): int = let
  val sp = airlock_int(p)
  val se = airlock_int(en)
  val tl = doc_text_len(d)
in
  if sp >= 0 then (if sp <= se then (if se <= tl then skip_spaces_m(d, sp, se) else en) else en) else en
end

fun parse_digits_m{nD1,tD1:nat} {p:nat}{e:int | p <= e; e <= tD1} .<e - p>. (d: !DocOf(nD1, tD1), p: int(p), e: int(e), acc: int): @(int, int) =
  if p < e then let
    val c = doc_byte_at(d, p)
  in
    if ige(c, 48) andalso ile(c, 57) then
      parse_digits_m(d, p + 1, e, iadd(imul(acc, 10), isub(c, 48)))
    else @(p, acc)
  end else @(e, acc)

fun parse_digits{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int): @(int, int) = let
  val sp = airlock_int(p)
  val se = airlock_int(en)
  val tl = doc_text_len(d)
in
  if sp >= 0 then (if sp <= se then (if se <= tl then parse_digits_m(d, sp, se, 0) else @(en, 0)) else @(en, 0)) else @(en, 0)
end

fun parse_image_dim{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p1: int, en: int, w: int): @(int, int) = let
  val p2 = skip_spaces(d, p1, en)
in
  if ilt(p2, en) then (case+ text_ix(doc_text_len(d), p2) of
  | ~None_vt() => @(0, 0)
  | ~Some_vt(q2) => let
    val c = doc_byte_at(d, q2)
  in
    if ieq(c, 120) orelse ieq(c, 88) then let
      val p3 = skip_spaces(d, iadd(p2, 1), en)
      val @(p4, h) = parse_digits(d, p3, en)
      val p5 = skip_spaces(d, p4, en)
    in
      if ieq(p5, en) andalso igt(h, 0) then @(w, h)
      else @(w, 0)
    end else @(0, 0)
  end) else if ieq(p2, en) then @(w, 0)
  else @(0, 0)
end

fun parse_image_size_str{nD1,tD1:nat}(d: !DocOf(nD1, tD1), st: int, en: int): @(int, int) = let
  val p0 = skip_spaces(d, st, en)
in
  if ilt(p0, en) then (case+ text_ix(doc_text_len(d), p0) of
  | ~None_vt() => @(0, 0)
  | ~Some_vt(q0) => let
    val c0 = doc_byte_at(d, q0)
  in
    if ieq(c0, 120) orelse ieq(c0, 88) then let
      val p1 = skip_spaces(d, iadd(p0, 1), en)
      val @(p2, h) = parse_digits(d, p1, en)
      val p3 = skip_spaces(d, p2, en)
    in
      if ieq(p3, en) andalso igt(h, 0) then @(0, h) else @(0, 0)
    end else let
      val @(p1, w) = parse_digits(d, p0, en)
    in
      if igt(w, 0) then parse_image_dim(d, p1, en, w) else @(0, 0)
    end
  end) else @(0, 0)
end

fun find_last_pipe_m{nD1,tD1:nat} {p,s:int | s - 1 <= p} .<p - s + 1>. (d: !DocOf(nD1, tD1), p: int(p), st: int(s)): int =
  if p >= st then (
    if doc_byte_is(d, p, CHAR_PIPE) then p
    else find_last_pipe_m(d, p - 1, st)
  ) else ~1

fun find_last_pipe{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, st: int): int = let
  val sp = airlock_int(p)
  val ss = airlock_int(st)
in
  if sp >= ss - 1 then find_last_pipe_m(d, sp, ss) else ~1
end
