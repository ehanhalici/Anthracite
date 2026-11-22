#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef IX_EXTRACT_DOC_FBUF_INITIAL_BYTES = 256
macdef IX_EXTRACT_DOC_OMAP_INITIAL_BYTES = 256
macdef HANDLE_DIR_CHILD_NAME_INITIAL_BYTES = 256


staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "search/ix_store.sats"
staload "search/ix_fold.sats"
staload "search/ix_build.sats"
staload "ui_workspace/common/ui_common.sats"

fun iand(a: int, n: int): int = anth_iand(a, n)

(* The path's last three bytes are read under one capacity guard. *)
fun md_suffix{c:nat}(b: !BufN(c), length: int): bool = let
  val n = airlock_int(length)
in
  if n >= 3 then (
    if n <= bufn_capacity(b) then
      ieq(bufn_get(b, n - 3), CHAR_DOT) andalso ieq(bufn_get(b, n - 2), 109) andalso ieq(bufn_get(b, n - 1), 100)
    else false
  ) else false
end

fun ends_with_md(b: &Buf >> _): bool = let
  val n = buf_len(b)
  val () = buf_index_var(b)
  val r = md_suffix(b, n)
  val () = buf_unindex_var(b)
in r end

(* The folded text holds f bytes inside its capacity c (checked once per leaf);
   every trigram at p has p + 3 <= f, so its three bytes are in range. *)
fun feed_trigrams{c,f,p:nat | f <= c; p <= f} .<f-p>. (ixb: !Buf, fid: int, fbuf: !BufN(c), f: int(f), p: int(p)): void =
  if p + 3 <= f then let
    val () = ix_bloom_set_trigram(ixb, fid, bufn_get(fbuf, p), bufn_get(fbuf, p + 1), bufn_get(fbuf, p + 2))
  in
    feed_trigrams(ixb, fid, fbuf, f, p + 1)
  end else ()

fun feed_checked{c:nat}(ixb: !Buf, fid: int, fbuf: !BufN(c), flen: int): void = let
  val f = airlock_int(flen)
in
  if f >= 0 then (if f <= bufn_capacity(fbuf) then feed_trigrams(ixb, fid, fbuf, f, 0) else anth_die_void())
  else anth_die_void()
end

fun feed_bloom_leaf(d: !Doc, fid: int, ixb: !Buf, cs: int, ce: int, fbuf: &Buf >> _, omap: &Buf >> _): void =
  if ige(isub(ce, cs), 3) then let
    val () = buf_set_len(fbuf, 0)
    val () = buf_set_len(omap, 0)
    val () = fold_range_doc(d, cs, ce, fbuf, omap)
    val flen = buf_len(fbuf)
    val () = buf_index_var(fbuf)
    val () = feed_checked(ixb, fid, fbuf, flen)
    val () = buf_unindex_var(fbuf)
  in
  end else ()

fun extract_heading(d: !Doc, fid: int, i: int, k: NodeKind, ixs: &Buf >> _, ixp: &Buf >> _, omap: &Buf >> _): void = let
  val cs0 = doc_node_cstart(d, i)
  val ce0 = doc_node_cend(d, i)
  val cs = if igt(ce0, cs0) then cs0 else doc_node_start(d, i)
  val ce = if igt(ce0, cs0) then ce0 else doc_node_end(d, i)
  val toff = buf_len(ixp)
  val () = buf_set_len(omap, 0)
  val () = fold_range_doc(d, cs, ce, ixp, omap)
  val tlen = isub(buf_len(ixp), toff)
  val line = doc_line_of(d, cs)
  val aux = doc_node_aux(d, i)
  val _ = ix_sym_add(ixs, fid, kind_code(k), doc_node_start(d, i), doc_node_end(d, i), line, toff, tlen, aux)
in
end

fun extract_child_sym(d: !Doc, fid: int, i: int, k: NodeKind, ck: NodeKind, aux: int, ixs: &Buf >> _, ixp: &Buf >> _, omap: &Buf >> _): void = let
  val c = doc_find_child(d, i, ck)
in
  if ige(c, 0) then let
    val cs = doc_node_start(d, c)
    val ce = doc_node_end(d, c)
    val toff = buf_len(ixp)
    val () = buf_set_len(omap, 0)
    val () = fold_range_doc(d, cs, ce, ixp, omap)
    val tlen = isub(buf_len(ixp), toff)
    val line = doc_line_of(d, cs)
    val _ = ix_sym_add(ixs, fid, kind_code(k), doc_node_start(d, i), doc_node_end(d, i), line, toff, tlen, aux)
  in
  end else ()
end

fun extract_sym_leaf(d: !Doc, fid: int, i: int, k: NodeKind, aux: int, ixs: &Buf >> _, ixp: &Buf >> _, omap: &Buf >> _): void = let
  val cs = doc_node_start(d, i)
  val ce = doc_node_end(d, i)
  val toff = buf_len(ixp)
  val () = buf_set_len(omap, 0)
  val () = fold_range_doc(d, cs, ce, ixp, omap)
  val tlen = isub(buf_len(ixp), toff)
  val line = doc_line_of(d, cs)
  val _ = ix_sym_add(ixs, fid, kind_code(k), cs, ce, line, toff, tlen, aux)
in
end

fun extract_one_sym(d: !Doc, fid: int, i: int, k: NodeKind, ixs: &Buf >> _, ixp: &Buf >> _, omap: &Buf >> _): void =
  if is_heading(k) then extract_heading(d, fid, i, k, ixs, ixp, omap)
  else if is_kind(k, KTag) then extract_sym_leaf(d, fid, i, k, 0, ixs, ixp, omap)
  else if is_kind(k, KWiki) then extract_child_sym(d, fid, i, k, KWikiTarget, 0, ixs, ixp, omap)
  else if is_kind(k, KLink) then extract_child_sym(d, fid, i, k, KLinkDest, 0, ixs, ixp, omap)
  else if is_kind(k, KTask) then extract_sym_leaf(d, fid, i, k, doc_node_aux(d, i), ixs, ixp, omap)
  else if is_kind(k, KCallout) then extract_child_sym(d, fid, i, k, KInfo, doc_node_aux(d, i), ixs, ixp, omap)
  else if is_kind(k, KCode) then extract_child_sym(d, fid, i, k, KInfo, 0, ixs, ixp, omap)
  else ()

fun is_searchable_leaf(k: NodeKind, flags: int): bool =
  if not(kind_is_leaf(k)) then false
  else if is_kind(k, KMark) orelse is_kind(k, KLinkDest) orelse is_kind(k, KLinkTitle) then false
  else if iand(flags, FL_READ_HIDDEN) != 0 then false
  else true

fun extract_node(d: !Doc, fid: int, i: int, ixs: &Buf >> _, ixp: &Buf >> _, ixb: !Buf, fbuf: &Buf >> _, omap: &Buf >> _): void = let
  val k = doc_node_kind(d, i)
  val flags = doc_node_flags(d, i)
  val () = extract_one_sym(d, fid, i, k, ixs, ixp, omap)
  val () = if is_searchable_leaf(k, flags) then
    feed_bloom_leaf(d, fid, ixb, doc_node_start(d, i), doc_node_end(d, i), fbuf, omap)
  else ()
in
end

(* left = n - i nodes remain; each step extracts one. *)
fun extract_loop_left {k:nat} .<k>. (
  left: int(k), d: !Doc, fid: int, i: int,
  ixs: &Buf >> _, ixp: &Buf >> _, ixb: !Buf, fbuf: &Buf >> _, omap: &Buf >> _
): void =
  if left = 0 then ()
  else let
    val () = extract_node(d, fid, i, ixs, ixp, ixb, fbuf, omap)
  in
    extract_loop_left(left - 1, d, fid, iadd(i, 1), ixs, ixp, ixb, fbuf, omap)
  end

implement ix_extract_doc(d, fid, ixs, ixp, ixb) = let
  val n = doc_nnodes(d)
  var fbuf = buf_make(IX_EXTRACT_DOC_FBUF_INITIAL_BYTES)
  var omap = buf_make(IX_EXTRACT_DOC_OMAP_INITIAL_BYTES)
  val () = extract_loop_left(airlock_nat(imax(0, n)), d, fid, 0, ixs, ixp, ixb, fbuf, omap)
  val () = buf_free(omap)
  val () = buf_free(fbuf)
in
end

(* Path index for the walk: open addressing over 32-bit slots holding fid+1
   (0 = empty). Replaces a scan of every known file per directory entry, which
   made cataloging a 5000-note vault quadratic in the number of files.
   The table, the path pool and the probed path are viewed through their
   capacities for one lookup; each stored range is checked once per record. *)
macdef PATH_HASH_MODULUS = 16777213
macdef PATH_HASH_MULTIPLIER = 31
macdef PATH_TABLE_MIN_SLOTS = 1024
fun hash_bytes{c,i,e:nat | e <= c; i <= e} .<e-i>. (b: !BufN(c), i: int(i), e: int(e), h: int): int =
  if i >= e then h else hash_bytes(b, i + 1, e, imod(iadd(imul(h, PATH_HASH_MULTIPLIER), bufn_get(b, i)), PATH_HASH_MODULUS))
fun path_hash{c:nat}(b: !BufN(c), at: int, length: int): int = let
  val a = airlock_int(at)
  val l = airlock_int(length)
in
  if a >= 0 then (
    if l >= 0 then (if a + l <= bufn_capacity(b) then hash_bytes(b, a, a + l, 7) else anth_die_int())
    else anth_die_int()
  ) else anth_die_int()
end
fun table_slots{c:nat}(table: !BufN(c)): int = idiv(bufn_len(table), WORD32_BYTES)
fun path_match{c,pc,o,l,i:nat | o + l <= c; l <= pc; i <= l} .<l-i>. (ixp: !BufN(c), o: int(o), p: !BufN(pc), l: int(l), i: int(i)): bool =
  if i >= l then true
  else if ine(bufn_get(ixp, o + i), bufn_get(p, i)) then false
  else path_match(ixp, o, p, l, i + 1)
fun same_path{c,pc:nat}(ixf: !Buf, ixp: !BufN(c), fid: int, path: !BufN(pc)): bool = let
  val poff = ix_file_get(ixf, fid, IX_F_PATHOFF)
  val plen = ix_file_get(ixf, fid, IX_F_PATHLEN)
  val o = airlock_int(poff)
  val l = airlock_int(plen)
in
  if ieq(plen, bufn_len(path)) then (
    if o >= 0 then (
      if l >= 0 then (
        if o + l <= bufn_capacity(ixp) then (if l <= bufn_capacity(path) then path_match(ixp, o, path, l, 0) else false)
        else false
      ) else false
    ) else false
  ) else false
end
fun probe{n,tc,c,pc:nat} .<n>. (left: int(n), table: !BufN(tc), ixf: !Buf, ixp: !BufN(c), path: !BufN(pc), slot: int): int =
  if left = 0 then ~1 else let
    val s = airlock_int(slot)
  in
    if s >= 0 then (
      if 4*s + 4 <= bufn_capacity(table) then let
        val entry = bufn_get32(table, s)
      in
        if ieq(entry, 0) then ~1
        else if same_path(ixf, ixp, isub(entry, 1), path) then isub(entry, 1)
        else probe(left - 1, table, ixf, ixp, path, imod(iadd(slot, 1), table_slots(table)))
      end else anth_die_int()
    ) else anth_die_int()
  end
fun table_find{tc,c,pc:nat}(table: !BufN(tc), ixf: !Buf, ixp: !BufN(c), path: !BufN(pc)): int = let
  val slots = table_slots(table)
in probe(airlock_nat(slots), table, ixf, ixp, path, imod(path_hash(path, 0, bufn_len(path)), slots)) end
fun free_slot{n,tc:nat} .<n>. (left: int(n), table: !BufN(tc), slot: int): int =
  if left = 0 then slot else let
    val s = airlock_int(slot)
  in
    if s >= 0 then (
      if 4*s + 4 <= bufn_capacity(table) then (
        if ieq(bufn_get32(table, s), 0) then slot
        else free_slot(left - 1, table, imod(iadd(slot, 1), table_slots(table)))
      ) else anth_die_int()
    ) else anth_die_int()
  end
fun put_slot{tc:nat}(table: !BufN(tc), slot: int, v: int): void = let
  val s = airlock_int(slot)
in
  if s >= 0 then (if 4*s + 4 <= bufn_capacity(table) then bufn_set32(table, s, v) else anth_die_void())
  else anth_die_void()
end
fun table_put{tc,c:nat}(table: !BufN(tc), ixf: !Buf, ixp: !BufN(c), fid: int): void = let
  val slots = table_slots(table)
  val start = imod(path_hash(ixp, ix_file_get(ixf, fid, IX_F_PATHOFF), ix_file_get(ixf, fid, IX_F_PATHLEN)), slots)
in put_slot(table, free_slot(airlock_nat(slots), table, start), iadd(fid, 1)) end
fun table_fill{n,tc,c:nat} .<n>. (left: int(n), table: !BufN(tc), ixf: !Buf, ixp: !BufN(c), fid: int): void =
  if left = 0 then () else let val () = table_put(table, ixf, ixp, fid) in table_fill(left - 1, table, ixf, ixp, iadd(fid, 1)) end
fun table_find_open(table: &Buf >> _, ixf: !Buf, ixp: &Buf >> _, path: &Buf >> _): int = let
  val () = buf_index_var(table)
  val () = buf_index_var(ixp)
  val () = buf_index_var(path)
  val found = table_find(table, ixf, ixp, path)
  val () = buf_unindex_var(path)
  val () = buf_unindex_var(ixp)
  val () = buf_unindex_var(table)
in found end
fun table_put_open(table: &Buf >> _, ixf: !Buf, ixp: &Buf >> _, fid: int): void = let
  val () = buf_index_var(table)
  val () = buf_index_var(ixp)
  val () = table_put(table, ixf, ixp, fid)
  val () = buf_unindex_var(ixp)
in buf_unindex_var(table) end
fun table_fill_open(table: &Buf >> _, ixf: !Buf, ixp: &Buf >> _, files: int): void = let
  val () = buf_index_var(table)
  val () = buf_index_var(ixp)
  val () = table_fill(airlock_nat(imax(0, files)), table, ixf, ixp, 0)
  val () = buf_unindex_var(ixp)
in buf_unindex_var(table) end
(* At most half full: rebuilt at twice the size when it would pass that. *)
fun table_make(ixf: !Buf, ixp: &Buf >> _, files: int): Buf = let
  fun size{n:nat} .<n>. (left: int(n),slots: int,need: int): int =
    if left = 0 then slots else if ige(slots,need) then slots else size(left-1,imul(slots,2),need)
  val slots=size(airlock_nat(32),PATH_TABLE_MIN_SLOTS,imul(iadd(files,1),2))
  val bytes=imul(slots,WORD32_BYTES)
  var table: Buf = buf_make(bytes)
  val ()=buf_zero(table) val ()=buf_set_len(table,bytes)
  val ()=table_fill_open(table,ixf,ixp,files)
in table end
fun table_reserve(table: &Buf >> _,ixf: !Buf,ixp: &Buf >> _): void =
  if ilt(imul(iadd(ix_file_count(ixf),1),2),idiv(buf_len(table),WORD32_BYTES)) then () else let
    val known=ix_file_count(ixf) val ()=buf_free(table) val ()=table := table_make(ixf,ixp,known) in () end

fun register_file(ixf: &Buf >> _, ixp: &Buf >> _, table: &Buf >> _, path: &Buf >> _, sz: int, mt: int): int = let
  val existing = table_find_open(table, ixf, ixp, path)
in
  if ige(existing, 0) then let
    val prev_sz = ix_file_get(ixf, existing, IX_F_SIZE)
    val prev_mt = ix_file_get(ixf, existing, IX_F_MTIME)
    val changed = ine(prev_sz, sz) orelse ine(prev_mt, mt)
    val () = if changed then ix_file_set(ixf, existing, IX_F_STATE, 1) else ()
    val () = ix_file_set(ixf, existing, IX_F_SIZE, sz)
    val () = ix_file_set(ixf, existing, IX_F_MTIME, mt)
  in
    existing
  end else let
    val poff = buf_len(ixp)
    val plen = buf_len(path)
    val () = buffer_append_range(ixp, path, 0, plen)
    val fid = ix_file_add(ixf, poff, plen, sz, mt, 1, 0, 0, 0)
    val () = table_reserve(table, ixf, ixp)
    val () = table_put_open(table, ixf, ixp, fid)
  in
    fid
  end
end

fun walk_file_entry(ixf: &Buf >> _, ixp: &Buf >> _, table: &Buf >> _, path: &Buf >> _): void =
  if ends_with_md(path) then let
    var mt: int = 0
    val sz = fs_size_mtime(buffer_c_string(path), mt)
    val _ = register_file(ixf, ixp, table, path, sz, mt)
  in
  end else ()

fun child_is_dir(isdir: int, child: !Buf): int =
  if ige(isdir, 0) then isdir else fs_isdir(buffer_c_string(child))

fun walk_dir_fuel_exhausted(dp: ptr, parent: !Buf, ixf: &Buf >> _, ixp: &Buf >> _, table: &Buf >> _, d: int, trunc: &int >> _): void = anth_die_void()

fun first_is_dot{c:nat}(name: !BufN(c)): bool =
  if bufn_capacity(name) >= 1 then ieq(bufn_get(name, 0), CHAR_DOT) else false

fun is_dot_or_empty(name: &Buf >> _): bool =
  if ieq(buf_len(name), 0) then true else let
    val () = buf_index_var(name)
    val r = first_is_dot(name)
    val () = buf_unindex_var(name)
  in r end

fun handle_dir_child {recfuel:nat} .<recfuel, 0>. (recfuel: int(recfuel), child: &Buf >> _, is_d: int, d: int, trunc: &int >> _, ixf: &Buf >> _, ixp: &Buf >> _, table: &Buf >> _): void =
  if recursion_fuel_available(recfuel) then (
    if is_d != 0 then (
      if ilt(d, MAX_INDEX_DEPTH) then let
        val ps = buffer_c_string(child)
        val sub_dp = dir_open(ps)
      in
        if sub_dp != 0 then (
          walk_dir_with_fuel(recfuel - 1, sub_dp, child, ixf, ixp, table, iadd(d, 1), trunc);
          dir_close(sub_dp)
        ) else ()
      end else trunc := 1
    ) else walk_file_entry(ixf, ixp, table, child)
  ) else ()

and walk_dir_with_fuel {recfuel:nat} .<recfuel, 1>. (recfuel: int(recfuel), dp: ptr, parent: !Buf, ixf: &Buf >> _, ixp: &Buf >> _, table: &Buf >> _, d: int, trunc: &int >> _): void =
  if recursion_fuel_available(recfuel) then let
    var name = buf_make(HANDLE_DIR_CHILD_NAME_INITIAL_BYTES)
    var isdir: int = 0
    val ok = dir_next_buf(dp, name, 255, isdir)
    val ns = buf_cstr(name)
    val () = buf_set_len(name, c_strlen(ns))
  in
    if ok = 0 then buf_free(name)
    else if is_dot_or_empty(name) then (
      buf_free(name); walk_dir_with_fuel(recfuel - 1, dp, parent, ixf, ixp, table, d, trunc)
    ) else let
      var child = join2(parent, name)
      val () = buf_free(name)
      (* readdir's d_type answers "directory?" without a stat; unknown -> stat. *)
      val is_d = child_is_dir(isdir, child)
      val () = handle_dir_child(recfuel - 1, child, is_d, d, trunc, ixf, ixp, table)
      val () = buf_free(child)
    in
      walk_dir_with_fuel(recfuel - 1, dp, parent, ixf, ixp, table, d, trunc)
    end
  end else walk_dir_fuel_exhausted(dp, parent, ixf, ixp, table, d, trunc)

implement ix_walk_vault(vault, ixf, ixp, trunc) = let
  val ps = buffer_c_string(vault)
  val dp = dir_open(ps)
in
  if dp != 0 then let
    val known = ix_file_count(ixf)
    var table = table_make(ixf, ixp, known)
    val () = walk_dir_with_fuel(airlock_nat(MAX_REC_FUEL), dp, vault, ixf, ixp, table, 0, trunc)
    val () = buf_free(table)
    val () = dir_close(dp)
  in
  end else ()
end

implement ix_index_file(path, fid, ixs, ixp, ixb) = let
  val doc = doc_open()
  val ok = doc_load(doc, path)
in
  if ok then let
    val sfirst = ix_sym_count(ixs)
    val () = ix_extract_doc(doc, fid, ixs, ixp, ixb)
    val scnt = isub(ix_sym_count(ixs), sfirst)
    val () = doc_free(doc)
  in
  end else doc_free(doc)
end

fun step_one_file(fid: int, ixf: &Buf >> _, ixs: &Buf >> _, ixp: &Buf >> _, ixb: !Buf): void = let
  val poff = ix_file_get(ixf, fid, IX_F_PATHOFF)
  val plen = ix_file_get(ixf, fid, IX_F_PATHLEN)
  var path = buf_make(iadd(plen, 1))
  val () = buffer_append_range(path, ixp, poff, iadd(poff, plen))
  val ps = buffer_c_string(path)
  val () = ix_index_file(ps, fid, ixs, ixp, ixb)
  val () = buf_free(path)
  val () = ix_file_set(ixf, fid, IX_F_STATE, 0)
in
end

(* left = nfiles - fid files remain; each step visits one. *)
fun step_loop_left {k:nat} .<k>. (left: int(k), fid: int, ixf: &Buf >> _, ixs: &Buf >> _, ixp: &Buf >> _, ixb: !Buf, start_ns: lint, budget_ns: lint): int =
  if left = 0 then 0
  else let
    val elapsed = mono_ns() - start_ns
  in
    if elapsed > budget_ns then 1
    else let
      val st = ix_file_get(ixf, fid, IX_F_STATE)
      val () = if ieq(st, 1) then step_one_file(fid, ixf, ixs, ixp, ixb) else ()
    in
      step_loop_left(left - 1, iadd(fid, 1), ixf, ixs, ixp, ixb, start_ns, budget_ns)
    end
  end

implement ix_step_all(vault, ixf, ixs, ixp, ixb, budget_ns) = let
  val nfiles = ix_file_count(ixf)
  val () = ix_bloom_ensure(ixb, nfiles)
  val start_ns = mono_ns()
in
  step_loop_left(airlock_nat(imax(0, nfiles)), 0, ixf, ixs, ixp, ixb, start_ns, budget_ns)
end
