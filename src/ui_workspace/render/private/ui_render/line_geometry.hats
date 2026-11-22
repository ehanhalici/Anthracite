staload "ui_workspace/text/ui_text_engine.sats"

staload "ui_workspace/visual/ui_wrap_marker.sats"

fun iand(a: int, n: int): int = anth_iand(a, n)

(* Left-to-right prefix measures over line[0, length): the geometry of a
   document that has no visual rows yet (visual_layout_refresh failed). *)
fun line_caret_advance(f: !Font, r: !Rend, line: !Buf, length: int, offset: int): int = let
  val k = imax(0, imin(offset, length)) in if igt(k, 0) then font_width_buf(f, r, line, k) else 0 end
fun utf8_lead_bytes(b0: int): int =
  if b0 < 0xC0 then 1 else if b0 < 0xE0 then 2 else if b0 < 0xF0 then 3 else 4
fun click_settle(f: !Font, r: !Rend, line: !Buf, length: int, target: int, best: int, distance: int): int =
  if ilt(iabs(isub(line_caret_advance(f, r, line, length, length), target)), distance) then length else best
(* left = bytes not yet passed (each step passes at least one). *)
fun click_scan{k:nat} .<k>. (left: int k, f: !Font, r: !Rend, line: !Buf, length: int, target: int,
  position: int, best: int, distance: int): int =
  if left = 0 then click_settle(f, r, line, length, target, best, distance)
  else if ige(position, length) then click_settle(f, r, line, length, target, best, distance) else let
    val width = line_caret_advance(f, r, line, length, position)
    val gap = iabs(isub(width, target))
    val best2 = if ilt(gap, distance) then position else best
    val distance2 = imin(gap, distance)
  in if ige(width, target) then click_settle(f, r, line, length, target, best2, distance2)
    else click_scan(left - 1, f, r, line, length, target, iadd(position, utf8_lead_bytes(buf_get(line, position))), best2, distance2) end
fun line_click_offset(f: !Font, r: !Rend, line: !Buf, length: int, target_x: int): int = let
  val target = imax(0, target_x)
in if ile(length, 0) then 0 else click_scan(airlock_nat(length), f, r, line, length, target, 0, 0, target) end
fun line_selection_span(f: !Font, r: !Rend, line: !Buf, length: int, sa: int, sb: int, at_eol: int,
  out_sx: &int >> _, out_sw: &int >> _): void =
  if ile(length, 0) orelse ige(sa, sb) then (out_sx := 0; out_sw := 4) else let
    val start = line_caret_advance(f, r, line, length, sa)
    val finish = line_caret_advance(f, r, line, length, sb)
    val () = seen_int(at_eol)
  in out_sx := start; out_sw := imax(isub(finish, start), 4) end
fun draw_wrap_arrow(f: !Font, r: !Rend, x: int, y: int, color: uint): void = ui_wrap_marker(r, x, y, color)

fun row_base_pos(f: !Font, r: !Rend, d: !Doc, rst: int, ren: int, colx: int, scratch: &Buf >> _): int = let
  val scap = buf_cap(scratch)
  val rlen = if igt(ren, rst) then doc_slice_buf(d, rst, ren, scratch, scap) else 0
  val is_rtl = if igt(rlen, 0) then ui_text_line_direction_code(f, scratch, rlen) else 0
  val wc = doc_get_wrap(d)
  val max_w = if wc > 0 then imul(wc, UI_WRAP_CELL_WIDTH) else 720
  val tw = if igt(rlen, 0) then font_width_buf(f, r, scratch, rlen) else 0
in
  if igt(is_rtl, 0) then iadd(colx, imax(0, isub(max_w, tw))) else colx
end

fun line_base_pos(f: !Font, r: !Rend, d: !Doc, li: int, colx: int, scratch: &Buf >> _): int = let
  val ls = doc_line_start(d, li)
  val le0 = if ilt(iadd(li, 1), doc_nlines(d)) then doc_line_start(d, iadd(li, 1)) else doc_len(d)
  val le = if igt(le0, ls) andalso ieq(doc_byte(d, isub(le0, 1)), CHAR_LF) then isub(le0, 1) else le0
in
  row_base_pos(f, r, d, ls, le, colx, scratch)
end

fun cache_free_fuel_exhausted(c: Cache): void = let val ()=anth_die_drop(c) in anth_die_void() end
fun cache_view_release(state: EmbedViewState): void = case+ state of
  | ~EmbedViewPending() => () | ~EmbedViewReady(key,geometry) => doc_geometry_dispose(geometry)
fun free_cached_texture(path: Buf,texture: uint): void = let val ()=buf_free(path) in rend_tex_free(texture) end
fun free_cached_document(path: Buf,doc: Doc): void = let val ()=buf_free(path) in doc_free(doc) end

fun cache_free_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), c: Cache): void =
  if recursion_fuel_available(recfuel) then (
    case+ c of
    | ~CNil() => ()
    | ~CWork(state,pins,rest) => let val ()=work_pins_free(pins)
      in cache_free_with_fuel(recfuel-1,rest) end
    | ~CView(path,stamp,state,rest) => let val ()=buf_free(path) val ()=cache_view_release(state)
      in cache_free_with_fuel(recfuel-1,rest) end
    | ~CSelection(_,path,rest) => let val ()=buf_free(path)
      in cache_free_with_fuel(recfuel-1,rest) end
    | ~CCons(p, t, _, _, rest) => let
        val () = free_cached_texture(p,t)
      in
        cache_free_with_fuel(recfuel - 1, rest)
      end
    | ~CEmbed(p, _, doc, _, _, rest) => let
        val () = free_cached_document(p,doc)
      in
        cache_free_with_fuel(recfuel - 1, rest)
      end
  ) else cache_free_fuel_exhausted(c)

implement cache_free(c) = cache_free_with_fuel(airlock_nat(MAX_REC_FUEL), c)

(* Texture entry of path: a read-only walk (the cache is not rebuilt). *)
fun cache_lookup_at{n:nat} .<n>. (fuel: int(n), c: !Cache, path: !Buf, tex: &uint >> _, w: &int >> _, h: &int >> _, hit: &Toggle >> _): void =
  if not(recursion_fuel_available(fuel)) then hit := Off else case+ c of
  | CNil() => hit := Off
  | CSelection(_, _, rest) => cache_lookup_at(fuel - 1, rest, path, tex, w, h, hit)
  | CWork(_, _, rest) => cache_lookup_at(fuel - 1, rest, path, tex, w, h, hit)
  | CView(_, _, _, rest) => cache_lookup_at(fuel - 1, rest, path, tex, w, h, hit)
  | CEmbed(_, _, _, _, _, rest) => cache_lookup_at(fuel - 1, rest, path, tex, w, h, hit)
  | CCons(p, t, iw, ih, rest) =>
    if buffer_equal_from(p, path, 0) then (tex := t; w := iw; h := ih; hit := On)
    else cache_lookup_at(fuel - 1, rest, path, tex, w, h, hit)

fun cache_lookup(c: Cache, path: !Buf, tex: &uint >> _, w: &int >> _, h: &int >> _, hit: &Toggle >> _): Cache = let
  val () = cache_lookup_at(airlock_nat(MAX_REC_FUEL), c, path, tex, w, h, hit) in c end

fun cache_put(c: Cache, path: Buf, tex: uint, w: int, h: int): Cache =
  CCons(path, tex, w, h, c)

#define MAX_EMBED_CACHE_ENTRIES 48

(* Unlinks embed entries of path in place: a current one is returned, stale ones are freed. *)
fun cache_take_embed_at{n:nat} .<n>. (fuel: int(n), c: &Cache >> _, path: !Buf, cur_mt: EmbedSourceStamp): Option_vt(Doc) =
  if not(recursion_fuel_available(fuel)) then None_vt() else case+ c of
  | CNil() => None_vt()
  | @CWork(_, _, rest) => let val r = cache_take_embed_at(fuel - 1, rest, path, cur_mt) prval () = fold@(c) in r end
  | @CView(_, _, _, rest) => let val r = cache_take_embed_at(fuel - 1, rest, path, cur_mt) prval () = fold@(c) in r end
  | @CSelection(_, _, rest) => let val r = cache_take_embed_at(fuel - 1, rest, path, cur_mt) prval () = fold@(c) in r end
  | @CCons(_, _, _, _, rest) => let val r = cache_take_embed_at(fuel - 1, rest, path, cur_mt) prval () = fold@(c) in r end
  | @CEmbed(p, mt, doc, _, _, rest) =>
    if buffer_equal_from(p, path, 0) then let
      val current = embedded_source_equal(mt, cur_mt)
      val tail = rest val found = doc val () = buf_free(p) val () = free@(c) val () = c := tail
    in if current then Some_vt(found) else let val () = doc_free(found) in cache_take_embed_at(fuel - 1, c, path, cur_mt) end end
    else let val r = cache_take_embed_at(fuel - 1, rest, path, cur_mt) prval () = fold@(c) in r end

fun cache_take_embed(c: Cache, path: !Buf, cur_mt: EmbedSourceStamp): @(Option_vt(Doc), Cache) = let
  var cells = c val doc = cache_take_embed_at(airlock_nat(MAX_REC_FUEL), cells, path, cur_mt)
in @(doc, cells) end

fun count_embeds_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), c: !Cache, acc: int): int =
  if recursion_fuel_available(recfuel) then (
    case+ c of
    | CNil() => acc
    | CWork(state,pins,rest) => count_embeds_with_fuel(recfuel-1,rest,acc)
    | CView(_,_,_,rest) => count_embeds_with_fuel(recfuel-1,rest,acc)
    | CSelection(_,_,rest) => count_embeds_with_fuel(recfuel-1,rest,acc)
    | CCons(_, _, _, _, rest) => count_embeds_with_fuel(recfuel - 1, rest, acc)
    | CEmbed(_, _, _, _, _, rest) => count_embeds_with_fuel(recfuel - 1, rest, iadd(acc, 1))
  ) else acc

fun retain_embed_position(path: !Buf,pinned: !Buf,keep: int,position: &int >> _): bool =
  if igt(buf_len(pinned),0) andalso buffer_equal_from(path,pinned,0) then true else let
    val retain=ilt(position,keep) val ()=position := iadd(position,1)
  in retain end
(* Keeps the pinned embed and the first keep others; frees the remaining embeds in place. *)
fun trim_embeds_at{n:nat} .<n>. (fuel: int(n), c: &Cache >> _, keep: int, pinned: !Buf, cur: &int >> _): void =
  if not(recursion_fuel_available(fuel)) then () else case+ c of
  | CNil() => ()
  | @CWork(_, _, rest) => let val () = trim_embeds_at(fuel - 1, rest, keep, pinned, cur) prval () = fold@(c) in () end
  | @CView(_, _, _, rest) => let val () = trim_embeds_at(fuel - 1, rest, keep, pinned, cur) prval () = fold@(c) in () end
  | @CSelection(_, _, rest) => let val () = trim_embeds_at(fuel - 1, rest, keep, pinned, cur) prval () = fold@(c) in () end
  | @CCons(_, _, _, _, rest) => let val () = trim_embeds_at(fuel - 1, rest, keep, pinned, cur) prval () = fold@(c) in () end
  | @CEmbed(p, _, doc, _, _, rest) =>
    if retain_embed_position(p, pinned, keep, cur) then let
      val () = trim_embeds_at(fuel - 1, rest, keep, pinned, cur) prval () = fold@(c) in () end
    else let val tail = rest val () = buf_free(p) val () = doc_free(doc) val () = free@(c) val () = c := tail
      in trim_embeds_at(fuel - 1, c, keep, pinned, cur) end

extern fun cache_pin_path(cache: !Cache,path: &Buf >> _): void
extern fun cache_pin_info(cache: !Cache): Option_vt(EmbeddedSelection)
extern fun selection_info_dispose(info: Option_vt(EmbeddedSelection)): void
fun cache_put_embed_trimmed(c: Cache, path: Buf, mt: EmbedSourceStamp, doc: Doc, cw: int, lh: int): Cache = let
  val n = count_embeds_with_fuel(airlock_nat(MAX_REC_FUEL), c, 0)
in
  if ige(n, MAX_EMBED_CACHE_ENTRIES) then let
    var cur: int = 0
    var pinned: Buf=buf_make(0) val ()=cache_pin_path(c,pinned)
    val keep=isub(isub(MAX_EMBED_CACHE_ENTRIES,1),if igt(buf_len(pinned),0) then 1 else 0)
    var c2 = c val () = trim_embeds_at(airlock_nat(MAX_REC_FUEL),c2,keep,pinned,cur)
    val ()=buf_free(pinned)
  in
    CEmbed(path, mt, doc, cw, lh, c2)
  end else
    CEmbed(path, mt, doc, cw, lh, c)
end

fun cache_put_embed(c0: Cache,path: Buf,stamp: EmbedSourceStamp,doc: Doc,width: int,height: int): Cache = let
  var cache: Cache=c0
  val ()=if ige(count_embeds_with_fuel(airlock_nat(MAX_REC_FUEL),cache,0),MAX_EMBED_CACHE_ENTRIES) then work_promote_documents(cache) else ()
  val owned: Cache=cache
in cache_put_embed_trimmed(owned,path,stamp,doc,width,height) end

datatype PathScan = ScanSeek | ScanCopy | ScanDone

fun scan_code(m: PathScan): int = case+ m of
  | ScanSeek() => 0
  | ScanCopy() => 1
  | ScanDone() => 2

fun is_scan(a: PathScan, b: PathScan): bool = scan_code(a) = scan_code(b)

fun take_advance(d: !Doc, mode: PathScan, i0: int, b0: int, dst: &Buf >> _): @(PathScan, int) =
  if is_scan(mode, ScanSeek) andalso ilt(iadd(i0, 1), b0) andalso ieq(doc_byte(d, i0), CHAR_LBRACKET) andalso ieq(doc_byte(d, iadd(i0, 1)), CHAR_LBRACKET) then
    @(ScanCopy(), iadd(i0, 2))
  else if is_scan(mode, ScanSeek) andalso ieq(doc_byte(d, i0), CHAR_LPAREN) then
    @(ScanCopy(), iadd(i0, 1))
  else if is_scan(mode, ScanCopy) andalso (ieq(doc_byte(d, i0), CHAR_PIPE) orelse ieq(doc_byte(d, i0), CHAR_HASH) orelse ieq(doc_byte(d, i0), CHAR_RBRACKET) orelse ieq(doc_byte(d, i0), CHAR_RPAREN)) then
    @(ScanDone(), b0)
  else let
    val () = if is_scan(mode, ScanCopy) then buf_push(dst, doc_byte(d, i0)) else ()
  in
    @(mode, iadd(i0, 1))
  end

(* A cursor step proven to advance: a dynamic next position is clamped into (p, e]. *)
fun cursor_next {p,e:int | p < e} (p: int(p), e: int(e), next: int): [q:int | p < q; q <= e] int(q) = let
  val sn = airlock_int(next)
in
  if sn <= p then p + 1 else if sn >= e then e else sn
end

fun take_path_m {p,e:int | p <= e} .<e - p>. (d: !Doc, mode: PathScan, i0: int(p), b0: int(e), dst: &Buf >> _): void =
  if i0 < b0 then let
    val nxt = take_advance(d, mode, i0, b0, dst)
  in
    take_path_m(d, nxt.0, cursor_next(i0, b0, nxt.1), b0, dst)
  end else ()

fun take_path_run(d: !Doc, mode: PathScan, i0: int, b0: int, dst: &Buf >> _): void = let
  val si = airlock_int(i0)
  val sb = airlock_int(b0)
in
  if si <= sb then take_path_m(d, mode, si, sb, dst) else ()
end
