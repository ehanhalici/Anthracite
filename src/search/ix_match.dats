#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef PUSH_MATCHED_HIT_RAW_OMAP_INITIAL_BYTES = 4
macdef SCAN_ONE_LINE_FLINE_INITIAL_BYTES = 64
macdef SCAN_ONE_LINE_OMAP_INITIAL_BYTES = 64
macdef LOAD_MATCH_DOC_TAB_TEXT_INITIAL_BYTES = 64
macdef IX_MATCH_SEARCH_POOL_INITIAL_BYTES = 64
macdef IX_MATCH_SEARCH_TERMS_INITIAL_BYTES = 64


staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "search/ix_store.sats"
staload "search/ix_fold.sats"
staload "search/ix_query.sats"
staload "flag.sats"
staload "search/ix_build.sats"
staload "search/ix_match.sats"

fun iand(a: int, n: int): int = anth_iand(a, n)

fun buf_push32(b: &Buf >> _, v: int): void = let
  val n = buf_len(b)
  val idx = idiv(n, 4)
  val need = iadd(n, 4)
  val () = if buf_cap(b) < need then buf_resize(b, imax(16, imul(need, 2))) else ()
  val () = buf_set_len(b, need)
  val () = buf_set32(b, idx, v)
in
end

fun push_jump(hjump: &Buf >> _, fid: int, line: int, col: int): void = (
  buf_push32(hjump, fid);
  buf_push32(hjump, line);
  buf_push32(hjump, col)
)

fun push_header(hits: &Buf >> _, hmeta: &Buf >> _, hn: &int >> _, path: !Buf, line: int): void = let
  val () = buf_ensure(hmeta, imul(iadd(hn, 2), 16))
  val () = buf_set32(hmeta, imul(hn, 4), ~1)
  val plen = buf_len(path)
  val () = buf_set32(hmeta, iadd(imul(hn, 4), 1), buf_len(hits))
  val () = buf_set32(hmeta, iadd(imul(hn, 4), 2), plen)
  val () = buf_set32(hmeta, iadd(imul(hn, 4), 3), line)
  val () = buffer_append_range(hits, path, 0, plen)
in
  hn := iadd(hn, 1)
end

fun push_hit(hits: &Buf >> _, hmeta: &Buf >> _, hn: &int >> _, b: !Buf, qlen: int, ls: int, le: int, at: int): void = let
  val () = buf_ensure(hmeta, imul(iadd(hn, 1), 16))
  val () = buf_set32(hmeta, imul(hn, 4), isub(at, ls))
  val () = buf_set32(hmeta, iadd(imul(hn, 4), 1), buf_len(hits))
  val () = buf_set32(hmeta, iadd(imul(hn, 4), 2), isub(le, ls))
  val () = buf_set32(hmeta, iadd(imul(hn, 4), 3), qlen)
  val () = buffer_append_range(hits, b, ls, le)
in
  hn := iadd(hn, 1)
end

fun bloom_check_term(ixb: !Buf, fid: int, pool: !Buf, toff: int, tlen: int): bool =
  if ilt(tlen, 3) then true
  else let
    val b0 = buf_get(pool, toff)
    val b1 = buf_get(pool, iadd(toff, 1))
    val b2 = buf_get(pool, iadd(toff, 2))
  in
    ix_bloom_test_trigram(ixb, fid, b0, b1, b2)
  end

(* left = nterms - ti terms remain; each step checks one. *)
fun bloom_check_terms_left {k:nat} .<k>. (left: int(k), ixb: !Buf, fid: int, pool: !Buf, terms: !Buf, ti: int): bool =
  if left = 0 then true
  else let
    val op_c = buf_get32(terms, imul(ti, 4))
    val toff = buf_get32(terms, iadd(imul(ti, 4), 1))
    val tlen = buf_get32(terms, iadd(imul(ti, 4), 2))
  in
    if op_c != 0 then bloom_check_terms_left(left - 1, ixb, fid, pool, terms, iadd(ti, 1))
    else if not(bloom_check_term(ixb, fid, pool, toff, tlen)) then false
    else bloom_check_terms_left(left - 1, ixb, fid, pool, terms, iadd(ti, 1))
  end

fun bloom_check_terms(ixb: !Buf, fid: int, pool: !Buf, terms: !Buf, nterms: int): bool =
  bloom_check_terms_left(airlock_nat(imax(0, nterms)), ixb, fid, pool, terms, 0)

(* Naive search: the candidate start s and the matched prefix length j (the
   haystack cursor is s + j). A match extends j; a mismatch moves the start on
   by one. (hlen - s, nlen - j) decreases lexicographically. *)
fun buf_find_sub_at {h,n,s,j:int | 0 <= s; s <= h; 0 <= j; j <= n} .<h-s, n-j>. (
  haystack: !Buf, hlen: int(h), needle: !Buf, nlen: int(n), s: int(s), j: int(j)
): int =
  if j >= nlen then s
  else if s + j >= hlen then ~1
  else if ieq(buf_get(haystack, s + j), buf_get(needle, j)) then
    buf_find_sub_at(haystack, hlen, needle, nlen, s, j + 1)
  else
    buf_find_sub_at(haystack, hlen, needle, nlen, s + 1, 0)

fun buf_find_sub(haystack: !Buf, hlen: int, needle: !Buf, nlen: int): int =
  if ilt(hlen, nlen) then ~1
  else if ieq(nlen, 0) then 0
  else let
    val h = airlock_nat(hlen)
    val n = airlock_nat(nlen)
  in
    if n > h then ~1
    else buf_find_sub_at(haystack, h, needle, n, 0, 0)
  end

fun match_line_term(fline: !Buf, flen: int, pool: !Buf, toff: int, tlen: int): int = let
  var nbuf = buf_make(iadd(tlen, 1))
  val () = buffer_append_range(nbuf, pool, toff, iadd(toff, tlen))
  val pos = buf_find_sub(fline, flen, nbuf, tlen)
  val () = buf_free(nbuf)
in
  pos
end

(* left = nterms - ti terms remain; each step matches one. *)
fun match_line_all_left {k:nat} .<k>. (left: int(k), fline: !Buf, flen: int, pool: !Buf, terms: !Buf, ti: int, first_pos: &int >> _): bool =
  if left = 0 then true
  else let
    val op_c = buf_get32(terms, imul(ti, 4))
    val toff = buf_get32(terms, iadd(imul(ti, 4), 1))
    val tlen = buf_get32(terms, iadd(imul(ti, 4), 2))
  in
    if op_c != 0 then match_line_all_left(left - 1, fline, flen, pool, terms, iadd(ti, 1), first_pos)
    else let
      val pos = match_line_term(fline, flen, pool, toff, tlen)
    in
      if ilt(pos, 0) then false
      else let
        val () = if ilt(first_pos, 0) then first_pos := pos else ()
      in
        match_line_all_left(left - 1, fline, flen, pool, terms, iadd(ti, 1), first_pos)
      end
    end
  end

fun push_matched_hit(d: !Doc, fid: int, path: !Buf, line: int, ls: int, le: int, terms: !Buf, orig_col: int, hits: &Buf >> _, hmeta: &Buf >> _, hjump: &Buf >> _, hn: &int >> _, hfile: &int >> _, headed: &int >> _): void = let
  val () = if ieq(headed, 0) then (push_header(hits, hmeta, hn, path, ~1); push_jump(hjump, fid, 0, 0); headed := 1) else ()
  val qlen = buf_get32(terms, 2)
  var raw_line = buf_make(iadd(isub(le, ls), 1))
  var raw_omap = buf_make(PUSH_MATCHED_HIT_RAW_OMAP_INITIAL_BYTES)
  val () = fold_range_doc(d, ls, le, raw_line, raw_omap)
  val rlen = buf_len(raw_line)
  val () = push_hit(hits, hmeta, hn, raw_line, qlen, 0, rlen, orig_col)
  val () = push_jump(hjump, fid, line, orig_col)
  val () = buf_free(raw_line)
  val () = buf_free(raw_omap)
in
  hfile := iadd(hfile, 1)
end

fun get_col_offset(omap: !Buf, first_pos: int, ls: int): int = let
  val olen = idiv(buf_len(omap), 4)
in
  (* first_pos = ~1: no match on this line, nothing to map. *)
  if ige(first_pos, 0) andalso ilt(first_pos, olen) then isub(buf_get32(omap, first_pos), ls)
  else first_pos
end

fun scan_one_line(d: !Doc, fid: int, path: !Buf, line: int, nlines: int, pool: !Buf, terms: !Buf, nterms: int, hits: &Buf >> _, hmeta: &Buf >> _, hjump: &Buf >> _, hn: &int >> _, hfile: &int >> _, headed: &int >> _): void = let
  val ls = doc_line_start(d, line)
  val le = if ilt(iadd(line, 1), nlines) then doc_line_start(d, iadd(line, 1)) else doc_len(d)
  var fline = buf_make(SCAN_ONE_LINE_FLINE_INITIAL_BYTES)
  var omap = buf_make(SCAN_ONE_LINE_OMAP_INITIAL_BYTES)
  val () = fold_range_doc(d, ls, le, fline, omap)
  val flen = buf_len(fline)
  var first_pos: int = ~1
  val matched = match_line_all_left(airlock_nat(imax(0, nterms)), fline, flen, pool, terms, 0, first_pos)
  val orig_col = get_col_offset(omap, first_pos, ls)
  val () = buf_free(fline)
  val () = buf_free(omap)
in
  if matched andalso ige(first_pos, 0) then
    push_matched_hit(d, fid, path, line, ls, le, terms, orig_col, hits, hmeta, hjump, hn, hfile, headed)
  else ()
end

(* left = nlines - line lines remain; each step scans one. *)
fun scan_doc_lines_left {k:nat} .<k>. (left: int(k), d: !Doc, fid: int, path: !Buf, nlines: int, line: int, pool: !Buf, terms: !Buf, nterms: int, hits: &Buf >> _, hmeta: &Buf >> _, hjump: &Buf >> _, hn: &int >> _, hfile: &int >> _, headed: &int >> _): void =
  if left = 0 then ()
  else if ige(hfile, MAX_HITS_PER_FILE) orelse ige(hn, MAX_SEARCH_HITS) then ()
  else let
    val () = scan_one_line(d, fid, path, line, nlines, pool, terms, nterms, hits, hmeta, hjump, hn, hfile, headed)
  in
    scan_doc_lines_left(left - 1, d, fid, path, nlines, iadd(line, 1), pool, terms, nterms, hits, hmeta, hjump, hn, hfile, headed)
  end

fun populate_doc_from_tab(doc: !Doc, tab_text: !Buf): void =
  doc_insert(doc, buf_ptr(tab_text), buf_len(tab_text))

fun load_match_doc(doc: !Doc, path: !Buf, tabs: !Tabs): bool = let
  var tab_text = buf_make(LOAD_MATCH_DOC_TAB_TEXT_INITIAL_BYTES)
  val found = tabs_copy_doc_text(tabs, path, tab_text)
in
  if found > 0 then let
    val () = populate_doc_from_tab(doc, tab_text)
    val () = buf_free(tab_text)
  in
    true
  end else let
    val () = buf_free(tab_text)
  in
    doc_load(doc, buffer_c_string(path))
  end
end

fun match_file_content(path: !Buf, fid: int, tabs: !Tabs, pool: !Buf, terms: !Buf, nterms: int, hits: &Buf >> _, hmeta: &Buf >> _, hjump: &Buf >> _, hn: &int >> _): int = let
  val doc = doc_open()
  val ok = load_match_doc(doc, path, tabs)
in
  if ok then let
    var hfile: int = 0
    var headed: int = 0
    val nlines = doc_nlines(doc)
    val () = scan_doc_lines_left(airlock_nat(imax(0, nlines)), doc, fid, path, nlines, 0, pool, terms, nterms, hits, hmeta, hjump, hn, hfile, headed)
    val () = doc_free(doc)
  in
    hfile
  end else (doc_free(doc); 0)
end

fun match_indexed_file(fid: int,tabs: !Tabs,ixf: !Buf,ixp: !Buf,pool: !Buf,terms: !Buf,nterms: int,
  hits: &Buf >> _,hmeta: &Buf >> _,hjump: &Buf >> _,hn: &int >> _): int = let
  val offset=ix_file_get(ixf,fid,IX_F_PATHOFF)
  val size=ix_file_get(ixf,fid,IX_F_PATHLEN)
  var path: Buf=buf_make(iadd(size,1))
  val ()=buffer_append_range(path,ixp,offset,iadd(offset,size))
  val count=match_file_content(path,fid,tabs,pool,terms,nterms,hits,hmeta,hjump,hn)
  val ()=buf_free(path)
in count end

(* left = nfiles - fid files remain; each step visits one. *)
fun match_files_left {k:nat} .<k>. (left: int(k), fid: int, tabs: !Tabs, ixf: !Buf, ixp: !Buf, ixb: !Buf, pool: !Buf, terms: !Buf, nterms: int, hits: &Buf >> _, hmeta: &Buf >> _, hjump: &Buf >> _, hn: &int >> _, nfiles_hit: &int >> _, is_partial: &int >> _): void =
  if left = 0 then ()
  else if ige(hn,MAX_SEARCH_HITS) then is_partial := 1
  else let
    val state=ix_file_get(ixf,fid,IX_F_STATE)
    val eligible=ine(state,2) andalso
      bloom_check_terms(ixb,fid,pool,terms,nterms)
    val ()=if eligible then let
      val count=match_indexed_file(fid,tabs,ixf,ixp,pool,terms,nterms,hits,hmeta,hjump,hn)
    in if igt(count,0) then nfiles_hit := iadd(nfiles_hit,1) else () end else ()
  in match_files_left(left-1,iadd(fid,1),tabs,ixf,ixp,ixb,pool,terms,nterms,
    hits,hmeta,hjump,hn,nfiles_hit,is_partial) end

implement ix_match_search(q, vault, tabs, ixf, ixs, ixp, ixb, hits, hmeta, hjump, hn, nfiles_hit, is_partial) = let
  var pool = buf_make(IX_MATCH_SEARCH_POOL_INITIAL_BYTES)
  var terms = buf_make(IX_MATCH_SEARCH_TERMS_INITIAL_BYTES)
  val nterms = ix_query_parse(q, pool, terms)
  val nfiles = ix_file_count(ixf)
in
  if igt(nterms, 0) then let
    val () = match_files_left(airlock_nat(imax(0, nfiles)), 0, tabs, ixf, ixp, ixb, pool, terms, nterms, hits, hmeta, hjump, hn, nfiles_hit, is_partial)
    val () = buf_free(pool)
    val () = buf_free(terms)
  in
  end else (buf_free(pool); buf_free(terms))
end

fun check_match_at(d: !Doc, p: int, q: !Buf, qlen: int): bool = let
  var fbuf = buf_make(iadd(qlen, 1))
  var omap = buf_make(iadd(qlen, 1))
  val () = fold_range_doc(d, p, iadd(p, qlen), fbuf, omap)
  var qbuf = buf_make(iadd(qlen, 1))
  var qomap = buf_make(iadd(qlen, 1))
  val () = fold_range_buf(q, 0, qlen, qbuf, qomap)
  val fl = buf_len(fbuf)
  val ql = buf_len(qbuf)
  val pos = buf_find_sub(fbuf, fl, qbuf, ql)
  val () = buf_free(fbuf)
  val () = buf_free(omap)
  val () = buf_free(qbuf)
  val () = buf_free(qomap)
in
  ige(pos, 0)
end

(* left = dlen - qlen - p + 1 start positions remain; each step tries one. *)
fun find_fwd_left {k:nat} .<k>. (left: int(k), d: !Doc, p: int, q: !Buf, qlen: int): int =
  if left = 0 then ~1
  else if check_match_at(d, p, q, qlen) then p
  else find_fwd_left(left - 1, d, iadd(p, 1), q, qlen)

(* left = p + 1 start positions remain (p down to 0). *)
fun find_bwd_left {k:nat} .<k>. (left: int(k), d: !Doc, p: int, q: !Buf, qlen: int): int =
  if left = 0 then ~1
  else if check_match_at(d, p, q, qlen) then p
  else find_bwd_left(left - 1, d, isub(p, 1), q, qlen)

fun find_sub_doc(d: !Doc, dlen: int, from_pos: int, q: !Buf, qlen: int, dir: int): int =
  if igt(dir, 0) then find_fwd_left(airlock_nat(imax(0, iadd(isub(isub(dlen, qlen), from_pos), 1))), d, from_pos, q, qlen)
  else find_bwd_left(airlock_nat(imax(0, iadd(from_pos, 1))), d, from_pos, q, qlen)

implement ix_doc_find(d, q, from_pos, dir) = let
  val dlen = doc_len(d)
  val qlen = buf_len(q)
in
  if ilt(dlen, qlen) orelse ieq(qlen, 0) then ~1
  else find_sub_doc(d, dlen, from_pos, q, qlen, dir)
end

(* left = n - i nodes remain; each step visits one. *)
fun reveal_loop_left {k:nat} .<k>. (left: int(k), d: !Doc, i: int, off: int): void =
  if left = 0 then ()
  else let
    val k = doc_node_kind(d, i)
    val st = doc_node_start(d, i)
  in
    if is_on(doc_node_collapsed(d,i)) andalso ige(off,doc_node_fold_body_start(d,i))
      andalso ilt(off,doc_node_fold_end(d,i)) then let
      val () = doc_toggle(d, i)
    in
      reveal_loop_left(left - 1, d, iadd(i, 1), off)
    end else
      reveal_loop_left(left - 1, d, iadd(i, 1), off)
  end

implement doc_reveal(d, off) =
  reveal_loop_left(airlock_nat(imax(0, doc_nnodes(d))), d, 0, off)
