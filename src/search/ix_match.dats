#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef PUSH_MATCHED_HIT_RAW_OMAP_INITIAL_BYTES = 4
macdef SCAN_ONE_LINE_FLINE_INITIAL_BYTES = 64
macdef SCAN_ONE_LINE_OMAP_INITIAL_BYTES = 64
macdef LOAD_MATCH_DOC_TAB_TEXT_INITIAL_BYTES = 64
macdef IX_MATCH_SEARCH_POOL_INITIAL_BYTES = 64
macdef IX_MATCH_SEARCH_TERMS_INITIAL_BYTES = 64

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "search/ix_store.sats"
staload "search/ix_fold.sats"
staload "search/ix_query.sats"
staload "flag.sats"
staload "search/ix_build.sats"
staload "effect/need.sats"
staload "search/ix_match.sats"

#include "search/private/ix_words/ix_push32.hats"

fun push_jump(hjump: &Buf >> _, fid: int, line: int, col: int): void =
    (ix_push32(hjump, fid); ix_push32(hjump, line); ix_push32(hjump, col))

(* A hit record is 4 words at hit number h (16 bytes). The table grows to hold
   16 * (h + 1) bytes, which the type of bufn_reserve proves, so the four word
   writes have no run-time check. The count h is below MAX_SEARCH_HITS + 1 (the scan stops
   at MAX_SEARCH_HITS); a negative one (the caller's count) writes nothing. *)
fun write_hit_record{h:int | h <= 200}(
    hmeta: &Buf >> _,
    h: int(h),
    w0: int,
    w1: int,
    w2: int,
    w3: int
): bool =
    if h < 0 then let
        val () = println!("event=ix_match status=rejected reason=negative_hit_count value=", h)
    in
        false
    end else let
        val () = buf_index_var(hmeta)
        val () = bufn_reserve(hmeta, 16 * (h + 1))
        val () = bufn_set32(hmeta, 4 * h, w0)
        val () = bufn_set32(hmeta, 4 * h + 1, w1)
        val () = bufn_set32(hmeta, 4 * h + 2, w2)
        val () = bufn_set32(hmeta, 4 * h + 3, w3)
        val () = buf_unindex_var(hmeta)
    in
        true
    end

(* The path's header row; the result is the hit count after it. *)
fun push_header{h:int | h <= 200}(
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    h: int(h),
    path: !Buf
): [r:int | h <= r; r <= h + 1] int(r) = let
    val plen = buf_len(path)
    val written = write_hit_record(hmeta, h, ~1, buf_len(hits), plen, ~1)
in
    if written then let
        val () = buffer_append_range(hits, path, 0, plen)
    in
        h + 1
    end else
        h
end

(* A matched line (its folded raw text b, whole) with the column of the match. *)
fun push_hit{h:int | h <= 200}(
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    h: int(h),
    b: !Buf,
    qlen: int,
    col: int
): [r:int | h <= r; r <= h + 1] int(r) = let
    val blen = buf_len(b)
    val written = write_hit_record(hmeta, h, col, buf_len(hits), blen, qlen)
in
    if written then let
        val () = buffer_append_range(hits, b, 0, blen)
    in
        h + 1
    end else
        h
end

(* The query terms are 4 words each (op, offset, length, aux) in terms, their
   text in pool. n terms fit terms (16 * n <= capacity, the run's type); each
   term's text range is a stored pair of words read by its gate against the pool. *)
fun bloom_check_term{pc,fi:nat | pc <= SZ_MAX}{o,l:int}(
    ixb: &Buf >> _,
    fid: int(fi),
    pool: !BufN(pc),
    toff: int(o),
    tlen: int(l)
): bool =
    if tlen < 3 then
        true
    else if toff >= 0 then (
        if toff <= bufn_capacity(pool) - 3 then
            ix_bloom_test_bytes(
                ixb,
                fid,
                bufn_get(pool, toff),
                bufn_get(pool, toff + 1),
                bufn_get(pool, toff + 2)
            )
        else
            true
    ) else
        true

fun bloom_check_terms_left
    {pc,tc,n,ti,fi:nat | 16 * n <= tc; ti <= n; pc <= SZ_MAX; tc <= SZ_MAX}
    .<n-ti>.
(ixb: &Buf >> _, fid: int(fi), pool: !BufN(pc), terms: !BufN(tc), n: int(n), ti: int(ti)): bool =
    if ti >= n then
        true
    else let
        val op_c = bufn_get32(terms, 4 * ti)
        val toff = bufn_get32(terms, 4 * ti + 1)
        val tlen = bufn_get32(terms, 4 * ti + 2)
    in
        if op_c != 0 then
            bloom_check_terms_left(ixb, fid, pool, terms, n, ti + 1)
        else if not(bloom_check_term(ixb, fid, pool, toff, tlen)) then
            false
        else
            bloom_check_terms_left(ixb, fid, pool, terms, n, ti + 1)
    end

(* Naive search: the candidate start s and the matched prefix length j (the
   haystack cursor is s + j). A match extends j; a mismatch moves the start on
   by one. (hlen - s, nlen - j) decreases lexicographically. The needle is the
   range [no, no + n) of its owner. *)
fun buf_find_sub_at
    {hc,nc,h,no,s,j:nat | h <= hc; s + j <= h; hc <= SZ_MAX; nc <= SZ_MAX}
    {n:pos | no + n <= nc; j <= n}
    .<h-s,n-j>.
(
    haystack: !BufN(hc),
    hlen: int(h),
    needle: !BufN(nc),
    no: int(no),
    nlen: int(n),
    s: int(s),
    j: int(j)
): [r:int | ~1 <= r; r < h] int(r) =
    if j >= nlen then
        s
    else if s + j >= hlen then
        ~1
    else if ieq(bufn_get(haystack, s + j), bufn_get(needle, no + j)) then
        buf_find_sub_at(haystack, hlen, needle, no, nlen, s, j + 1)
    else
        buf_find_sub_at(haystack, hlen, needle, no, nlen, s + 1, 0)

(* The first start of the needle [no, no + n) in the haystack's bytes, or ~1. An empty needle
   is found at 0. *)
fun buf_find_sub{hc,nc,no,n:nat | no + n <= nc; hc <= SZ_MAX; nc <= SZ_MAX}(
    haystack: !BufN(hc),
    needle: !BufN(nc),
    no: int(no),
    nlen: int(n)
): [r:int | ~1 <= r] int(r) = let
    val h = bufn_len(haystack)
in
    if h < nlen then
        ~1
    else if nlen = 0 then
        0
    else
        buf_find_sub_at(haystack, h, needle, no, nlen, 0, 0)
end

(* The stored range of a term read against the pool: the start of its text in the line, or
   ~1 when it is not there (a range outside the pool is not there either). *)
fun find_term{hc,pc:nat | hc <= SZ_MAX; pc <= SZ_MAX}{o,l:int}(
    hay: !BufN(hc),
    pool: !BufN(pc),
    toff: int(o),
    tlen: int(l)
): [r:int | ~1 <= r] int(r) =
    if tlen >= 0 then (
        if toff >= 0 then (
            if tlen <= bufn_capacity(pool) - toff then
                buf_find_sub(hay, pool, toff, tlen)
            else
                ~1
        ) else
            ~1
    ) else
        ~1

(* Every plain term must occur in the folded line; the result is the start of the first plain
   term (first_pos), or ~1 when a term is missing or no term is plain. *)
fun match_line_all_left
    {hc,pc,tc,n,ti:nat | 16 * n <= tc; ti <= n; hc <= SZ_MAX; pc <= SZ_MAX; tc <= SZ_MAX}
    {f:int | f >= ~1}
    .<n-ti>.
(
    hay: !BufN(hc),
    pool: !BufN(pc),
    terms: !BufN(tc),
    n: int(n),
    ti: int(ti),
    first_pos: int(f)
): [r:int | r >= ~1] int(r) =
    if ti >= n then
        first_pos
    else let
        val op_c = bufn_get32(terms, 4 * ti)
        val toff = bufn_get32(terms, 4 * ti + 1)
        val tlen = bufn_get32(terms, 4 * ti + 2)
    in
        if op_c != 0 then
            match_line_all_left(hay, pool, terms, n, ti + 1, first_pos)
        else let
            val pos = find_term(hay, pool, toff, tlen)
        in
            if pos < 0 then
                ~1
            else if first_pos < 0 then
                match_line_all_left(hay, pool, terms, n, ti + 1, pos)
            else
                match_line_all_left(hay, pool, terms, n, ti + 1, first_pos)
        end
    end

(* The length word of the first term (n >= 1 terms fill 16 * n >= 16 bytes). *)
fun query_length{tc,n:pos | 16 * n <= tc; tc <= SZ_MAX}(terms: !BufN(tc), n: int(n)): int =
    bufn_get32(terms, 2)

(* The matched line [ls, le) and its column: a header first when the file has none yet, then
   the hit row. The result is the hit count after them. *)
fun push_matched_hit
    {nD1,tD1:nat}
    {tc,n:pos | 16 * n <= tc; tc <= SZ_MAX}
    {s,e:nat | s <= e; e <= tD1}
    {h:int | h < 200}
(
    d: !DocOf(nD1, tD1),
    fid: int,
    path: !Buf,
    line: int,
    ls: int(s),
    le: int(e),
    terms: !BufN(tc),
    n: int(n),
    orig_col: int,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    h0: int(h),
    headed: &int >> _
): [r:int | r <= h + 2] int(r) = let
    prval () = doc_bounds(d)
    val h1 = (
        if ieq(headed, 0) then let
            val h1 = push_header(hits, hmeta, h0, path)
            val () = push_jump(hjump, fid, 0, 0)
            val () = headed := 1
        in
            h1
        end else
            h0
    ): [r:int | h <= r; r <= h + 1] int(r)
    val qlen = query_length(terms, n)
    var raw_line = buf_make(le - ls + 1)
    var raw_omap = buf_make(PUSH_MATCHED_HIT_RAW_OMAP_INITIAL_BYTES)
    val () = fold_span_doc(d, ls, le, raw_line, raw_omap)
    val h2 = push_hit(hits, hmeta, h1, raw_line, qlen, orig_col)
    val () = push_jump(hjump, fid, line, orig_col)
    val () = buf_free(raw_line)
    val () = buf_free(raw_omap)
in
    h2
end

(* The source column of folded position p (an offset map word of the line, minus the line
   start). The map holds one word per folded byte, so p below the word count is a proven read. *)
fun get_col_offset{oc:nat}{p:int | p >= ~1}(omap: !BufN(oc), p: int(p), ls: int): int =
    if p < 0 then
        p
    else if p < bufn_len(omap) / 4 then
        isub(bufn_get32(omap, p), ls)
    else
        p

(* The line's folded text is matched against the terms; a match is pushed. The result is 1
   when the line was pushed (a hit of the file), else 0. *)
fun scan_one_line
    {nD1,tD1:nat}
    {pc:nat}
    {tc,n:pos | 16 * n <= tc; n <= 8; pc <= SZ_MAX; tc <= SZ_MAX}
    {l:nat | l <= DOC_LINE_MAX}
    {h:int | h < 200}
(
    d: !DocOf(nD1, tD1),
    fid: int,
    path: !Buf,
    line: int(l),
    nlines: int,
    pool: !BufN(pc),
    terms: !BufN(tc),
    n: int(n),
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    h: int(h),
    hn: &int >> _,
    headed: &int >> _
): [m:nat | m <= 1] int(m) = let
    val ls0 = doc_line_start(d, line)
    val le0 = (
        if line + 1 < nlines then
            doc_line_start(d, line + 1)
        else
            doc_text_len(d)
    ): int
    val @(ls, le) = doc_span(d, ls0, le0)
    var fline = buf_make(SCAN_ONE_LINE_FLINE_INITIAL_BYTES)
    var omap = buf_make(SCAN_ONE_LINE_OMAP_INITIAL_BYTES)
    val () = fold_span_doc(d, ls, le, fline, omap)
    val () = buf_index_var(fline)
    val first_pos = match_line_all_left(fline, pool, terms, n, 0, ~1)
    val () = buf_unindex_var(fline)
    val () = buf_index_var(omap)
    val orig_col = get_col_offset(omap, first_pos, ls)
    val () = buf_unindex_var(omap)
    val () = buf_free(fline)
    val () = buf_free(omap)
in
    if first_pos >= 0 then let
        val h2 = push_matched_hit(
            d,
            fid,
            path,
            line,
            ls,
            le,
            terms,
            n,
            orig_col,
            hits,
            hmeta,
            hjump,
            h,
            headed
        )
        val () = hn := h2
    in
        1
    end else
        0
end

(* left = nlines - line lines remain; each step scans one. The file's hit count hfile stays
   at most MAX_HITS_PER_FILE; the caller's hit count hn is read once per line. *)
fun scan_doc_lines_left
    {nD1,tD1:nat}
    {k:pos}
    {pc:nat}
    {tc,n:pos | 16 * n <= tc; n <= 8; pc <= SZ_MAX; tc <= SZ_MAX}
    {l,f:nat | l + k <= DOC_LINE_MAX; f <= 8}
    .<k>.
(
    left: int(k),
    d: !DocOf(nD1, tD1),
    fid: int,
    path: !Buf,
    nlines: int,
    line: int(l),
    pool: !BufN(pc),
    terms: !BufN(tc),
    n: int(n),
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    hn: &int >> _,
    hfile: int(f),
    headed: &int >> _
): [r:nat | r <= 8] int(r) =
    if hfile >= MAX_HITS_PER_FILE then
        hfile
    else let
        val [h:int] h = airlock_int(hn)
    in
        if h >= MAX_SEARCH_HITS then
            hfile
        else let
            val m = scan_one_line(
                d,
                fid,
                path,
                line,
                nlines,
                pool,
                terms,
                n,
                hits,
                hmeta,
                hjump,
                h,
                hn,
                headed
            )
        in
            if left > 1 then
                scan_doc_lines_left(
                    left - 1,
                    d,
                    fid,
                    path,
                    nlines,
                    line + 1,
                    pool,
                    terms,
                    n,
                    hits,
                    hmeta,
                    hjump,
                    hn,
                    hfile + m,
                    headed
                )
            else
                hfile + m
        end
    end

fun populate_doc_from_tab(doc: &Doc >> Doc, tab_text: !Buf): void =
    doc_insert(doc, buf_ptr(tab_text), buf_len(tab_text))

(* The matches of one loaded document: the rows it added (its header included). *)
fun match_doc{pc:nat}{tc,n:pos | 16 * n <= tc; n <= 8; pc <= SZ_MAX; tc <= SZ_MAX}(
    dd: Doc,
    path: !Buf,
    fid: int,
    pool: !BufN(pc),
    terms: !BufN(tc),
    n: int(n),
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    hn: &int >> _
): [r:nat | r <= 8] int(r) = let
    var headed: int = 0
    val nlines = doc_nlines(dd)
    val hfile = (
        if nlines > 0 then
            scan_doc_lines_left(
                nlines,
                dd,
                fid,
                path,
                nlines,
                0,
                pool,
                terms,
                n,
                hits,
                hmeta,
                hjump,
                hn,
                0,
                headed
            )
        else
            0
    ): [r:nat | r <= 8] int(r)
    val () = doc_free(dd)
in
    hfile
end

fun file_path{n,i:nat | i < n}(fid: int(i), ixf: !IxFilesOf(n), ixp: !Buf): Buf = let
    val offset = ix_file_get(ixf, fid, IX_F_PATHOFF)
    val size = ix_file_get(ixf, fid, IX_F_PATHLEN)
    var path: Buf = buf_make(iadd(size, 1))
    val () = buffer_append_range(path, ixp, offset, iadd(offset, size))
in
    path
end

(* The term table holds the n terms the parse pushed (16 bytes each); reserving those bytes
   states it in the type and grows nothing. *)
implement ix_match_start(q) = let
    var pool = buf_make(IX_MATCH_SEARCH_POOL_INITIAL_BYTES)
    var terms = buf_make(IX_MATCH_SEARCH_TERMS_INITIAL_BYTES)
    val nterms = ix_query_parse(q, pool, terms)
    var tb = buf_index_open(terms)
    val () = bufn_reserve(tb, 16 * nterms)
in
    IxMatchRunOf(buf_index_open(pool), tb, nterms, 0)
end

implement ix_match_free(run) = let
    val+ ~IxMatchRunOf(pool, terms, nterms, fid) = run
in
    bufn_free(pool);
    bufn_free(terms)
end

(* Files from fid on (fid + left = the catalog's count, so every fid is a record): one the
   index does not admit is passed; one open in a tab is matched in its text; the first other
   one stops the walk with its request. *)
fun next_from
    {nf,k,pc,tc,n,fi:nat |
        16 * n <= tc;
        n <= 8;
        n > 0;
        pc <= SZ_MAX;
        tc <= SZ_MAX;
        fi + k == nf;
        32 * nf <= SZ_MAX
    }
    .<k>.
(
    left: int(k),
    pool: BufN(pc),
    terms: BufN(tc),
    n: int(n),
    fid: int(fi),
    tabs: !Tabs,
    ixf: !IxFilesOf(nf),
    ixp: !Buf,
    ixb: &Buf >> _,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    hn: &int >> _,
    nfiles_hit: &int >> _,
    is_partial: &int >> _
): IxMatch =
    if left = 0 then
        IxMatchDone(IxMatchRunOf(pool, terms, n, fid))
    else if ige(hn, MAX_SEARCH_HITS) then let
        val () = is_partial := 1
    in
        IxMatchDone(IxMatchRunOf(pool, terms, n, fid))
    end else let
        val state = ix_file_get(ixf, fid, IX_F_STATE)
        val eligible = ine(state, 2) andalso bloom_check_terms_left(ixb, fid, pool, terms, n, 0)
    in
        if not(eligible) then
            next_from(
                left - 1,
                pool,
                terms,
                n,
                fid + 1,
                tabs,
                ixf,
                ixp,
                ixb,
                hits,
                hmeta,
                hjump,
                hn,
                nfiles_hit,
                is_partial
            )
        else let
            val path = file_path(fid, ixf, ixp)
            var tab_text = buf_make(LOAD_MATCH_DOC_TAB_TEXT_INITIAL_BYTES)
            val found = tabs_copy_doc_text(tabs, path, tab_text)
        in
            if found > 0 then let
                var doc: Doc = doc_open()
                val () = populate_doc_from_tab(doc, tab_text)
                val () = buf_free(tab_text)
                val count = match_doc(doc, path, fid, pool, terms, n, hits, hmeta, hjump, hn)
                val () = buf_free(path)
                val () =
                    if count > 0 then
                        nfiles_hit := iadd(nfiles_hit, 1)
                    else
                        ()
            in
                next_from(
                    left - 1,
                    pool,
                    terms,
                    n,
                    fid + 1,
                    tabs,
                    ixf,
                    ixp,
                    ixb,
                    hits,
                    hmeta,
                    hjump,
                    hn,
                    nfiles_hit,
                    is_partial
                )
            end else let
                val () = buf_free(tab_text)
                val need = NeedNote(need_path_of(path))
                val () = buf_free(path)
            in
                IxMatchAsk(need, IxMatchRunOf(pool, terms, n, fid))
            end
        end
    end

implement ix_match_next(
    run,
    tabs,
    ixf,
    ixp,
    ixb,
    hits,
    hmeta,
    hjump,
    hn,
    nfiles_hit,
    is_partial
) = let
    val+ ~IxMatchRunOf(pool, terms, nterms, fid) = run
    val count = ix_file_count(ixf)
in
    if nterms = 0 then
        IxMatchDone(IxMatchRunOf(pool, terms, nterms, count))
    else if fid <= count then
        next_from(
            count - fid,
            pool,
            terms,
            nterms,
            fid,
            tabs,
            ixf,
            ixp,
            ixb,
            hits,
            hmeta,
            hjump,
            hn,
            nfiles_hit,
            is_partial
        )
    else
        IxMatchDone(IxMatchRunOf(pool, terms, nterms, fid))
end

(* The answer for the run's file. A run past the catalog (no such record) stays where it is:
   the next step ends it. *)
implement ix_match_answer(run, a, ixf, ixp, hits, hmeta, hjump, hn, nfiles_hit) = let
    val+ ~IxMatchRunOf(pool, terms, nterms, fid) = run
in
    if fid < ix_file_count(ixf) then let
        val path = file_path(fid, ixf, ixp)
        var doc: Doc = doc_open()
        val ok = doc_load_read(doc, buffer_c_string(path), answer_note(a))
        val dd = doc
        val count = (
            if nterms > 0 then (
                if ok then
                    match_doc(dd, path, fid, pool, terms, nterms, hits, hmeta, hjump, hn)
                else let
                    val () = doc_free(dd)
                in
                    0
                end
            ) else let
                val () = doc_free(dd)
            in
                0
            end
        ): [r:nat | r <= 8] int(r)
        val () = buf_free(path)
        val () =
            if count > 0 then
                nfiles_hit := iadd(nfiles_hit, 1)
            else
                ()
    in
        IxMatchRunOf(pool, terms, nterms, fid + 1)
    end else let
        val () = answer_free(a)
    in
        IxMatchRunOf(pool, terms, nterms, fid)
    end
end

(* The text [p, p + k) folded, cut at the end of the text. *)
fun fold_from{nD1,tD1:nat}{p,k:nat | p < tD1; k <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    k: int(k),
    dst: &Buf >> _,
    omap: &Buf >> _
): void = let
    prval () = doc_bounds(d)
    val t = doc_text_len(d)
in
    if p + k > t then
        fold_span_doc(d, p, t, dst, omap)
    else
        fold_span_doc(d, p, p + k, dst, omap)
end

(* The text [p, p + qlen) (cut at the end of the text) folded contains the folded query. *)
fun check_match_at{nD1,tD1:nat}{p,k:nat | p < tD1; k <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    qbuf: !Buf,
    qlen: int(k)
): bool = let
    var fbuf = buf_make(qlen + 1)
    var omap = buf_make(qlen + 1)
    val () = fold_from(d, p, qlen, fbuf, omap)
    val () = buf_index_var(fbuf)
    val () = buf_index_borrow(qbuf)
    val pos = buf_find_sub(fbuf, qbuf, 0, bufn_len(qbuf))
    val () = buf_unindex_borrow(qbuf)
    val () = buf_unindex_var(fbuf)
    val () = buf_free(fbuf)
    val () = buf_free(omap)
in
    pos >= 0
end

(* left start positions remain from p on (p + left - 1 is the last one, below t). *)
fun find_fwd_left{nD1,tD1:nat}{k,p,q:nat | p + k <= tD1; q <= SZ_MAX} .<k>. (
    left: int(k),
    d: !DocOf(nD1, tD1),
    p: int(p),
    qbuf: !Buf,
    qlen: int(q)
): [r:int | r >= ~1] int(r) =
    if left = 0 then
        ~1
    else if check_match_at(d, p, qbuf, qlen) then
        p
    else let
        prval () = doc_bounds(d)
    in
        find_fwd_left(left - 1, d, p + 1, qbuf, qlen)
    end

(* left = p + 1 start positions remain (p down to 0). *)
fun find_bwd_left{nD1,tD1:nat}{p,q:nat | p < tD1; q <= SZ_MAX} .<p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    qbuf: !Buf,
    qlen: int(q)
): [r:int | r >= ~1] int(r) =
    if check_match_at(d, p, qbuf, qlen) then
        p
    else if p > 0 then
        find_bwd_left(d, p - 1, qbuf, qlen)
    else
        ~1

(* The start positions to try: forwards from from_pos (from 0 when it is negative) to t - qlen,
   backwards from from_pos (from t - 1 when it is past the text) down to 0. A start at or past
   the end of the text folds no byte, and one before 0 none either, so they never match. *)
fun find_first{nD1,tD1:nat}{q:pos | q <= tD1}(
    d: !DocOf(nD1, tD1),
    t: int(tD1),
    qlen: int(q),
    from_pos: int,
    dir: int,
    qbuf: !Buf
): [r:int | r >= ~1] int(r) = let
    prval () = doc_bounds(d)
    val g = text_ix(t, from_pos)
in
    if dir > 0 then (
        if g.found then (
            if g.at <= t - qlen then
                find_fwd_left(t - qlen - g.at + 1, d, g.at, qbuf, qlen)
            else
                ~1
        ) else if from_pos < 0 then
            find_fwd_left(t - qlen + 1, d, 0, qbuf, qlen)
        else
            ~1
    ) else if g.found then
        find_bwd_left(d, g.at, qbuf, qlen)
    else if from_pos < 0 then
        ~1
    else
        find_bwd_left(d, t - 1, qbuf, qlen)
end

(* The query is folded once; each start position folds its part of the text. *)
implement ix_doc_find(d, q, from_pos, dir) = let
    prval () = doc_bounds(d)
    val t = doc_text_len(d)
    val qlen = buf_len(q)
in
    if t < qlen then
        ~1
    else if qlen = 0 then
        ~1
    else let
        var qbuf = buf_make(qlen + 1)
        var qomap = buf_make(qlen + 1)
        val () = fold_whole_buf(q, qbuf, qomap)
        val r = find_first(d, t, qlen, from_pos, dir, qbuf)
        val () = buf_free(qbuf)
        val () = buf_free(qomap)
    in
        r
    end
end

(* Each step visits one of the n nodes. *)
fun reveal_loop{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    off: int
): void =
    if i >= n then
        ()
    else let
        prval () = doc_bounds(d)
        val () =
            if is_on(doc_node_collapsed_at(d, i))
                andalso ige(off, doc_node_fold_body_start_at(d, i))
                andalso ilt(off, doc_node_fold_end_at(d, i))
            then
                doc_toggle(d, i)
            else
                ()
    in
        reveal_loop(d, n, i + 1, off)
    end

implement doc_reveal(d, off) = reveal_loop(d, doc_node_count(d), 0, off)
