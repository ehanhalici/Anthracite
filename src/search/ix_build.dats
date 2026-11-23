#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef IX_EXTRACT_DOC_FBUF_INITIAL_BYTES = 256
macdef IX_EXTRACT_DOC_OMAP_INITIAL_BYTES = 256
macdef HANDLE_DIR_CHILD_NAME_INITIAL_BYTES = 256


staload "mem.sats"
staload "os/fs_buf.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "search/ix_store.sats"
staload "search/ix_fold.sats"
staload "search/ix_build.sats"
staload "data_ast/syntax/ast_dump.sats"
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
fun feed_trigrams{c,f,p:nat | f <= c; p <= f} .<f-p>. (ixb: &Buf >> _, fid: int, fbuf: !BufN(c), f: int(f), p: int(p)): void =
  if p + 3 <= f then let
    (* A false result means the filter holds no bytes for this file: the file is
       then never excluded by the filter, so no trigram is lost. *)
    val _ = ix_bloom_set_trigram(ixb, fid, bufn_get(fbuf, p), bufn_get(fbuf, p + 1), bufn_get(fbuf, p + 2))
  in
    feed_trigrams(ixb, fid, fbuf, f, p + 1)
  end else ()

fun feed_checked{c:nat}(ixb: &Buf >> _, fid: int, fbuf: !BufN(c)): void =
  feed_trigrams(ixb, fid, fbuf, bufn_len(fbuf), 0)

fun feed_bloom_leaf{nD1,tD1:nat}(d: !DocOf(nD1, tD1), fid: int, ixb: &Buf >> _, cs: int, ce: int, fbuf: &Buf >> _, omap: &Buf >> _): void =
  if ige(isub(ce, cs), 3) then let
    val () = buf_clear(fbuf)
    val () = buf_clear(omap)
    val () = fold_range_doc(d, cs, ce, fbuf, omap)
    val () = buf_index_var(fbuf)
    val () = feed_checked(ixb, fid, fbuf)
    val () = buf_unindex_var(fbuf)
  in
  end else ()

fun extract_heading{nD1,tD1:nat}{i:nat | i < nD1}(d: !DocOf(nD1, tD1), fid: int, i: int(i), k: NodeKind, ixs: &Buf >> _, ixp: &Buf >> _, omap: &Buf >> _): void = let
  val cs0 = doc_node_cstart_at(d, i)
  val ce0 = doc_node_cend_at(d, i)
  val cs = if igt(ce0, cs0) then cs0 else doc_node_start_at(d, i)
  val ce = if igt(ce0, cs0) then ce0 else doc_node_end_at(d, i)
  val toff = buf_len(ixp)
  val () = buf_clear(omap)
  val () = fold_range_doc(d, cs, ce, ixp, omap)
  val tlen = isub(buf_len(ixp), toff)
  val line = doc_line_of(d, cs)
  val aux = doc_node_aux_at(d, i)
  val _ = ix_sym_add(ixs, fid, kind_code(k), doc_node_start_at(d, i), doc_node_end_at(d, i), line, toff, tlen, aux)
in
end

fun extract_child_sym{nD1,tD1:nat}{i:nat | i < nD1}(d: !DocOf(nD1, tD1), fid: int, i: int(i), k: NodeKind, ck: NodeKind, aux: int, ixs: &Buf >> _, ixp: &Buf >> _, omap: &Buf >> _): void = let
  val c = doc_find_child(d, i, ck)
in
  case+ node_ix(doc_node_count(d), c) of
  | ~None_vt() => ()
  | ~Some_vt(c) => let
    val cs = doc_node_start_at(d, c)
    val ce = doc_node_end_at(d, c)
    val toff = buf_len(ixp)
    val () = buf_clear(omap)
    val () = fold_range_doc(d, cs, ce, ixp, omap)
    val tlen = isub(buf_len(ixp), toff)
    val line = doc_line_of(d, cs)
    val _ = ix_sym_add(ixs, fid, kind_code(k), doc_node_start_at(d, i), doc_node_end_at(d, i), line, toff, tlen, aux)
  in
  end
end

fun extract_sym_leaf{nD1,tD1:nat}{i:nat | i < nD1}(d: !DocOf(nD1, tD1), fid: int, i: int(i), k: NodeKind, aux: int, ixs: &Buf >> _, ixp: &Buf >> _, omap: &Buf >> _): void = let
  val cs = doc_node_start_at(d, i)
  val ce = doc_node_end_at(d, i)
  val toff = buf_len(ixp)
  val () = buf_clear(omap)
  val () = fold_range_doc(d, cs, ce, ixp, omap)
  val tlen = isub(buf_len(ixp), toff)
  val line = doc_line_of(d, cs)
  val _ = ix_sym_add(ixs, fid, kind_code(k), cs, ce, line, toff, tlen, aux)
in
end

fun extract_one_sym{nD1,tD1:nat}{i:nat | i < nD1}(d: !DocOf(nD1, tD1), fid: int, i: int(i), k: NodeKind, ixs: &Buf >> _, ixp: &Buf >> _, omap: &Buf >> _): void =
  if is_heading(k) then extract_heading(d, fid, i, k, ixs, ixp, omap)
  else if is_kind(k, KTag) then extract_sym_leaf(d, fid, i, k, 0, ixs, ixp, omap)
  else if is_kind(k, KWiki) then extract_child_sym(d, fid, i, k, KWikiTarget, 0, ixs, ixp, omap)
  else if is_kind(k, KLink) then extract_child_sym(d, fid, i, k, KLinkDest, 0, ixs, ixp, omap)
  else if is_kind(k, KTask) then extract_sym_leaf(d, fid, i, k, doc_node_aux_at(d, i), ixs, ixp, omap)
  else if is_kind(k, KCallout) then extract_child_sym(d, fid, i, k, KInfo, doc_node_aux_at(d, i), ixs, ixp, omap)
  else if is_kind(k, KCode) then extract_child_sym(d, fid, i, k, KInfo, 0, ixs, ixp, omap)
  else ()

fun is_searchable_leaf(k: NodeKind, flags: int): bool =
  if not(kind_is_leaf(k)) then false
  else if is_kind(k, KMark) orelse is_kind(k, KLinkDest) orelse is_kind(k, KLinkTitle) then false
  else if iand(flags, FL_READ_HIDDEN) != 0 then false
  else true

fun extract_node{nD1,tD1:nat}{i:nat | i < nD1}(d: !DocOf(nD1, tD1), fid: int, i: int(i), ixs: &Buf >> _, ixp: &Buf >> _, ixb: &Buf >> _, fbuf: &Buf >> _, omap: &Buf >> _): void = let
  val k = doc_node_kind_at(d, i)
  val flags = doc_node_flags_at(d, i)
  val () = extract_one_sym(d, fid, i, k, ixs, ixp, omap)
  val () = if is_searchable_leaf(k, flags) then
    feed_bloom_leaf(d, fid, ixb, doc_node_start_at(d, i), doc_node_end_at(d, i), fbuf, omap)
  else ()
in
end

(* Each step extracts one of the n nodes. *)
fun extract_loop{nD1,tD1:nat}{i:nat | i <= nD1} .<nD1-i>. (
  d: !DocOf(nD1, tD1), n: int(nD1), fid: int, i: int(i),
  ixs: &Buf >> _, ixp: &Buf >> _, ixb: &Buf >> _, fbuf: &Buf >> _, omap: &Buf >> _
): void =
  if i >= n then ()
  else let
    val () = extract_node(d, fid, i, ixs, ixp, ixb, fbuf, omap)
  in
    extract_loop(d, n, fid, i + 1, ixs, ixp, ixb, fbuf, omap)
  end

implement ix_extract_doc(d, fid, ixs, ixp, ixb) = let
  val n = doc_node_count(d)
  var fbuf = buf_make(IX_EXTRACT_DOC_FBUF_INITIAL_BYTES)
  var omap = buf_make(IX_EXTRACT_DOC_OMAP_INITIAL_BYTES)
  val () = extract_loop(d, n, fid, 0, ixs, ixp, ixb, fbuf, omap)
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
(* The probed path hashes from byte 0; the hash is a non-negative value (bytes
   are unsigned). The test is the proof; the logged fallback (slot hash 0) is
   never reached by a hash of bytes, and the slot only places the probe. *)
fun hash_whole{c:nat}(b: !BufN(c)): [h:nat] int(h) = let
  val h = airlock_int(hash_bytes(b, 0, bufn_len(b), 7))
in
  if h >= 0 then h else let
    val () = println!("event=ix_build status=rejected reason=negative_path_hash value=", h)
  in 0 end
end
(* A stored path range [at, at + length) is checked once against the pool; a
   range outside it is rejected with ~1 (the record is not indexable). *)
fun range_hash{c:nat}(b: !BufN(c), at: int, length: int): int = let
  val a = airlock_int(at)
  val l = airlock_int(length)
in
  if a >= 0 then (if l >= 0 then (if a + l <= bufn_capacity(b) then hash_bytes(b, a, a + l, 7) else ~1) else ~1)
  else ~1
end
fun path_match{c,pc,o,l,i:nat | o + l <= c; l <= pc; i <= l} .<l-i>. (ixp: !BufN(c), o: int(o), p: !BufN(pc), l: int(l), i: int(i)): bool =
  if i >= l then true
  else if ine(bufn_get(ixp, o + i), bufn_get(p, i)) then false
  else path_match(ixp, o, p, l, i + 1)
(* The stored entry is a record id read from the table: parsed once, a record the
   catalog does not hold is not a match. *)
fun same_path_at{n,c,pc:nat}{i:nat | i < n}(ixf: !IxFilesOf(n), ixp: !BufN(c), fid: int(i), path: !BufN(pc)): bool = let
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
fun same_path{n,c,pc:nat}(ixf: !IxFilesOf(n), ixp: !BufN(c), fid: int, path: !BufN(pc)): bool =
  case+ ix_file_ix(ixf, fid) of
  | ~Some_vt(i) => same_path_at(ixf, ixp, i, path)
  | ~None_vt() => false
(* A slot of a table of capacity tc is a word index k with 4k + 4 <= tc. The
   table has tc / 4 slots; the successor wraps to slot 0 past the last one. *)
fun next_slot{tc,k:nat | 4*k+4 <= tc}(tc: int(tc), k: int(k)): [j:nat | 4*j+4 <= tc] int(j) =
  if 4*(k+1)+4 <= tc then k + 1 else 0
fun probe{nf,n,tc,c,pc,k:nat | 4*k+4 <= tc} .<n>. (left: int(n), table: !BufN(tc), ixf: !IxFilesOf(nf), ixp: !BufN(c), path: !BufN(pc), slot: int(k)): int =
  if left = 0 then ~1 else let
    val entry = bufn_get32(table, slot)
  in
    if ieq(entry, 0) then ~1
    else if same_path(ixf, ixp, isub(entry, 1), path) then isub(entry, 1)
    else probe(left - 1, table, ixf, ixp, path, next_slot(bufn_capacity(table), slot))
  end
fun table_find{nf,tc,c,pc:nat}(table: !BufN(tc), ixf: !IxFilesOf(nf), ixp: !BufN(c), path: !BufN(pc)): int = let
  val slots = bufn_capacity(table) / WORD32_BYTES
in
  if slots > 0 then let
    val (_ | start) = nmod2_g1int_int1<intknd>(hash_whole(path), slots)
  in probe(slots, table, ixf, ixp, path, start) end
  else ~1
end
fun free_slot{n,tc,k:nat | 4*k+4 <= tc} .<n>. (left: int(n), table: !BufN(tc), slot: int(k)): [j:nat | 4*j+4 <= tc] int(j) =
  if left = 0 then slot
  else if ieq(bufn_get32(table, slot), 0) then slot
  else free_slot(left - 1, table, next_slot(bufn_capacity(table), slot))
fun put_hashed{tc,h:nat}(table: !BufN(tc), h: int(h), v: int): void = let
  val slots = bufn_capacity(table) / WORD32_BYTES
in
  if slots > 0 then let
    val (_ | start) = nmod2_g1int_int1<intknd>(h, slots)
  in bufn_set32(table, free_slot(slots, table, start), v) end
  else ()
end
(* A stored record whose path range is outside the pool is not indexed. *)
fun table_put{n,tc,c:nat}{i:nat | i < n}(table: !BufN(tc), ixf: !IxFilesOf(n), ixp: !BufN(c), fid: int(i)): void = let
  val h = airlock_int(range_hash(ixp, ix_file_get(ixf, fid, IX_F_PATHOFF), ix_file_get(ixf, fid, IX_F_PATHLEN)))
in
  if h >= 0 then put_hashed(table, h, iadd(fid, 1)) else ()
end
(* left records remain from fid on, fid + left <= n: every id is below n. *)
fun table_fill{n,k,tc,c,i:nat | i + k <= n} .<k>. (left: int(k), table: !BufN(tc), ixf: !IxFilesOf(n), ixp: !BufN(c), fid: int(i)): void =
  if left = 0 then () else let val () = table_put(table, ixf, ixp, fid) in table_fill(left - 1, table, ixf, ixp, fid + 1) end
fun table_find_open{nf:nat}(table: &Buf >> _, ixf: !IxFilesOf(nf), ixp: &Buf >> _, path: &Buf >> _): int = let
  val () = buf_index_var(table)
  val () = buf_index_var(ixp)
  val () = buf_index_var(path)
  val found = table_find(table, ixf, ixp, path)
  val () = buf_unindex_var(path)
  val () = buf_unindex_var(ixp)
  val () = buf_unindex_var(table)
in found end
fun table_put_path(table: &Buf >> _, path: &Buf >> _, fid: int): void = let
  val () = buf_index_var(table)
  val () = buf_index_var(path)
  val () = put_hashed(table, hash_whole(path), iadd(fid, 1))
  val () = buf_unindex_var(path)
in buf_unindex_var(table) end
fun table_fill_open{n:nat}(table: &Buf >> _, ixf: !IxFilesOf(n), ixp: &Buf >> _): void = let
  val () = buf_index_var(table)
  val () = buf_index_var(ixp)
  val () = table_fill(ix_file_count(ixf), table, ixf, ixp, 0)
  val () = buf_unindex_var(ixp)
in buf_unindex_var(table) end
(* At most half full: rebuilt at twice the size when it would pass that. *)
fun table_make{n:nat}(ixf: !IxFilesOf(n), ixp: &Buf >> _): Buf = let
  val files = ix_file_count(ixf)
  fun size{n,s:nat} .<n>. (left: int(n),slots: int(s),need: int): [r:nat] int(r) =
    if left = 0 then slots else if slots >= need then slots else size(left-1,2*slots,need)
  val slots=size(32,PATH_TABLE_MIN_SLOTS,2*(files+1))
  val bytes=WORD32_BYTES*slots
  var table: Buf = buf_make(bytes)
  val ()=buf_zero(table) val ()=buf_extend(table,bytes)
  val ()=table_fill_open(table,ixf,ixp)
in table end
fun table_reserve{n:nat}(table: &Buf >> _,ixf: !IxFilesOf(n),ixp: &Buf >> _): void =
  if ilt(imul(iadd(ix_file_count(ixf),1),2),idiv(buf_len(table),WORD32_BYTES)) then () else let
    val ()=buf_free(table) val ()=table := table_make(ixf,ixp) in () end

(* A known file: its stored size and mtime are compared and refreshed. false when
   the table entry names no record of the catalog (the file is then added as new). *)
fun refresh_known{n:nat}(ixf: !IxFilesOf(n), existing: int, sz: int, mt: int): bool =
  case+ ix_file_ix(ixf, existing) of
  | ~Some_vt(i) => let
      val prev_sz = ix_file_get(ixf, i, IX_F_SIZE)
      val prev_mt = ix_file_get(ixf, i, IX_F_MTIME)
      val changed = ine(prev_sz, sz) orelse ine(prev_mt, mt)
      val () = if changed then ix_file_set(ixf, i, IX_F_STATE, 1) else ()
      val () = ix_file_set(ixf, i, IX_F_SIZE, sz)
      val () = ix_file_set(ixf, i, IX_F_MTIME, mt)
    in true end
  | ~None_vt() => false

fun register_file(ixf: &IxFiles >> _, ixp: &Buf >> _, table: &Buf >> _, path: &Buf >> _, sz: int, mt: int): int = let
  val existing = table_find_open(table, ixf, ixp, path)
in
  if ige(existing, 0) andalso refresh_known(ixf, existing, sz, mt) then existing
  else let
    val poff = buf_len(ixp)
    val plen = buf_len(path)
    val () = buffer_append_range(ixp, path, 0, plen)
    val fid = ix_file_add(ixf, poff, plen, sz, mt, 1, 0, 0, 0)
    val () = table_reserve(table, ixf, ixp)
    val () = table_put_path(table, path, fid)
  in
    fid
  end
end

fun walk_file_entry(ixf: &IxFiles >> _, ixp: &Buf >> _, table: &Buf >> _, path: &Buf >> _): void =
  if ends_with_md(path) then let
    var mt: int = 0
    val sz = fs_size_mtime(buffer_c_string(path), mt)
    val _ = register_file(ixf, ixp, table, path, sz, mt)
  in
  end else ()

fun child_is_dir(isdir: int, child: !Buf): int =
  if ige(isdir, 0) then isdir else fs_isdir(buffer_c_string(child))

fun first_is_dot{c:nat}(name: !BufN(c)): bool =
  if bufn_capacity(name) >= 1 then ieq(bufn_get(name, 0), CHAR_DOT) else false

fun is_dot_or_empty(name: &Buf >> _): bool =
  if ieq(buf_len(name), 0) then true else let
    val () = buf_index_var(name)
    val r = first_is_dot(name)
    val () = buf_unindex_var(name)
  in r end

(* The walk is bounded by two natural counters instead of a fuel budget (the
   name walk_dir_with_fuel is kept for its [[bounded_recursion]] entry): dl is
   the number of directory levels still allowed below the current one
   (MAX_INDEX_DEPTH at the vault root) and e the entries still to read in the
   current directory (MAX_INDEX_FILES + 1 at its start). A subdirectory below
   the depth limit, or an entry past the budget, sets trunc. *)
fun handle_dir_child {dl,e:nat} .<dl, e, 0>. (dl: int(dl), e: int(e), child: &Buf >> _, is_d: int, trunc: &int >> _, ixf: &IxFiles >> _, ixp: &Buf >> _, table: &Buf >> _): void =
  if is_d != 0 then (
    if dl > 0 then let
      val ps = buffer_c_string(child)
      val sub_dp = dir_open(ps)
    in
      if sub_dp != 0 then (
        walk_dir_with_fuel(dl - 1, MAX_INDEX_FILES + 1, sub_dp, child, ixf, ixp, table, trunc);
        dir_close(sub_dp)
      ) else ()
    end else trunc := 1
  ) else walk_file_entry(ixf, ixp, table, child)

and walk_dir_with_fuel {dl,e:nat} .<dl, e, 1>. (dl: int(dl), e: int(e), dp: ptr, parent: !Buf, ixf: &IxFiles >> _, ixp: &Buf >> _, table: &Buf >> _, trunc: &int >> _): void =
  if e = 0 then trunc := 1
  else let
    var name = buf_make(HANDLE_DIR_CHILD_NAME_INITIAL_BYTES)
    var isdir: int = 0
    val ok = dir_next_buf(dp, name, 255, isdir)
    val () = buf_trim_nul(name)
  in
    if ok = 0 then buf_free(name)
    else if is_dot_or_empty(name) then (
      buf_free(name); walk_dir_with_fuel(dl, e - 1, dp, parent, ixf, ixp, table, trunc)
    ) else let
      var child = join2(parent, name)
      val () = buf_free(name)
      (* readdir's d_type answers "directory?" without a stat; unknown -> stat. *)
      val is_d = child_is_dir(isdir, child)
      val () = handle_dir_child(dl, e, child, is_d, trunc, ixf, ixp, table)
      val () = buf_free(child)
    in
      walk_dir_with_fuel(dl, e - 1, dp, parent, ixf, ixp, table, trunc)
    end
  end

implement ix_walk_vault(vault, ixf, ixp, trunc) = let
  val ps = buffer_c_string(vault)
  val dp = dir_open(ps)
in
  if dp != 0 then let
    var table = table_make(ixf, ixp)
    val () = walk_dir_with_fuel(MAX_INDEX_DEPTH, MAX_INDEX_FILES + 1, dp, vault, ixf, ixp, table, trunc)
    val () = buf_free(table)
    val () = dir_close(dp)
  in
  end else ()
end

implement ix_index_file(path, fid, ixs, ixp, ixb) = let
  var doc: Doc = doc_open()
  val ok = doc_load(doc, path)
  val dd = doc
in
  if ok then let
    val sfirst = ix_sym_count(ixs)
    val () = ix_extract_doc(dd, fid, ixs, ixp, ixb)
    val scnt = isub(ix_sym_count(ixs), sfirst)
    val () = doc_free(dd)
  in
  end else doc_free(dd)
end

fun step_one_file{n,i:nat | i < n}(fid: int(i), ixf: !IxFilesOf(n), ixs: &Buf >> _, ixp: &Buf >> _, ixb: &Buf >> _): void = let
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

(* left = n - fid files remain; each step visits one. *)
fun step_loop_left {n,k,i:nat | i + k <= n} .<k>. (left: int(k), fid: int(i), ixf: !IxFilesOf(n), ixs: &Buf >> _, ixp: &Buf >> _, ixb: &Buf >> _, start_ns: lint, budget_ns: lint): [r:nat | r <= 1] int(r) =
  if left = 0 then 0
  else let
    val elapsed = mono_ns() - start_ns
  in
    if elapsed > budget_ns then 1
    else let
      val st = ix_file_get(ixf, fid, IX_F_STATE)
      val () = if ieq(st, 1) then step_one_file(fid, ixf, ixs, ixp, ixb) else ()
    in
      step_loop_left(left - 1, fid + 1, ixf, ixs, ixp, ixb, start_ns, budget_ns)
    end
  end

fun step_all_in{n:nat}(ixf: !IxFilesOf(n), ixs: &Buf >> _, ixp: &Buf >> _, ixb: &Buf >> _, budget_ns: lint): [r:nat | r <= 1] int(r) = let
  val nfiles = ix_file_count(ixf)
  val () = ix_bloom_ensure(ixb, nfiles)
  val start_ns = mono_ns()
in
  step_loop_left(nfiles, 0, ixf, ixs, ixp, ixb, start_ns, budget_ns)
end

implement ix_step_all(vault, ixf, ixs, ixp, ixb, budget_ns) = step_all_in(ixf, ixs, ixp, ixb, budget_ns)
