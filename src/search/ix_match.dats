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

fun iand(a: int, n: int): int = anth_iand(a, n)

#include "search/private/ix_words/ix_push32.hats"

fun push_jump(hjump: &Buf >> _, fid: int, line: int, col: int): void =
    (ix_push32(hjump, fid); ix_push32(hjump, line); ix_push32(hjump, col))

(* A hit record is 4 words at hit number hn (16 bytes). The table grows to hold
   16 * (hn + 1) bytes, which the type of bufn_reserve proves, so the four word
   writes have no run-time check. *)
fun write_hit_record(hmeta: &Buf >> _, hn: int, w0: int, w1: int, w2: int, w3: int): bool = let
    val h = airlock_int(hn)
in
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
end

fun push_header(hits: &Buf >> _, hmeta: &Buf >> _, hn: &int >> _, path: !Buf, line: int): void = let
    val plen = buf_len(path)
    val written = write_hit_record(hmeta, hn, ~1, buf_len(hits), plen, line)
in
    if written then let
        val () = buffer_append_range(hits, path, 0, plen)
    in
        hn := iadd(hn, 1)
    end else
        ()
end

fun push_hit(
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hn: &int >> _,
    b: !Buf,
    qlen: int,
    ls: int,
    le: int,
    at: int
): void = let
    val written = write_hit_record(hmeta, hn, isub(at, ls), buf_len(hits), isub(le, ls), qlen)
in
    if written then let
        val () = buffer_append_range(hits, b, ls, le)
    in
        hn := iadd(hn, 1)
    end else
        ()
end

(* The query terms are 4 words each (op, offset, length, aux) in terms, their
   text in pool. n terms fit terms (16*n <= capacity, checked once per search);
   each term's text range is checked against pool once, where it is read. *)
fun bloom_check_term{pc:nat}(
    ixb: &Buf >> _,
    fid: int,
    pool: !BufN(pc),
    toff: int,
    tlen: int
): bool =
    if ilt(tlen, 3) then
        true
    else let
        val o = airlock_int(toff)
    in
        if o >= 0 then (
            if o + 3 <= bufn_capacity(pool) then
                ix_bloom_test_trigram(
                    ixb,
                    fid,
                    bufn_get(pool, o),
                    bufn_get(pool, o + 1),
                    bufn_get(pool, o + 2)
                )
            else
                true
        ) else
            true
    end

fun bloom_check_terms_left{pc,tc,n,ti:nat | 16 * n <= tc; ti <= n} .<n-ti>. (
    ixb: &Buf >> _,
    fid: int,
    pool: !BufN(pc),
    terms: !BufN(tc),
    n: int(n),
    ti: int(ti)
): bool =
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

fun bloom_check_terms{pc,tc:nat}(
    ixb: &Buf >> _,
    fid: int,
    pool: !BufN(pc),
    terms: !BufN(tc),
    nterms: int
): bool = let
    val n = airlock_int(nterms)
in
    if n >= 0 then (
        if 16 * n <= bufn_capacity(terms) then
            bloom_check_terms_left(ixb, fid, pool, terms, n, 0)
        else
            true
    ) else
        true
end

(* Naive search: the candidate start s and the matched prefix length j (the
   haystack cursor is s + j). A match extends j; a mismatch moves the start on
   by one. (hlen - s, nlen - j) decreases lexicographically. The needle is the
   range [no, no + n) of its owner. *)
fun buf_find_sub_at{hc,nc,h,no,n,s,j:nat | h <= hc; no + n <= nc; s <= h; j <= n} .<h-s,n-j>. (
    haystack: !BufN(hc),
    hlen: int(h),
    needle: !BufN(nc),
    no: int(no),
    nlen: int(n),
    s: int(s),
    j: int(j)
): int =
    if j >= nlen then
        s
    else if s + j >= hlen then
        ~1
    else if ieq(bufn_get(haystack, s + j), bufn_get(needle, no + j)) then
        buf_find_sub_at(haystack, hlen, needle, no, nlen, s, j + 1)
    else
        buf_find_sub_at(haystack, hlen, needle, no, nlen, s + 1, 0)

fun buf_find_sub{hc,nc:nat}(
    haystack: !BufN(hc),
    hlen: int,
    needle: !BufN(nc),
    noff: int,
    nlen: int
): int = let
    val h = airlock_int(hlen)
    val n = airlock_int(nlen)
    val o = airlock_int(noff)
in
    if h < 0 then
        ~1
    else if n < 0 then
        ~1
    else if o < 0 then
        ~1
    else if h > bufn_capacity(haystack) then
        ~1
    else if o + n > bufn_capacity(needle) then
        ~1
    else if h < n then
        ~1
    else if n = 0 then
        0
    else
        buf_find_sub_at(haystack, h, needle, o, n, 0, 0)
end

(* left = nterms - ti terms remain; each step matches one. *)
fun match_line_all_left{hc,pc,tc,n,ti:nat | 16 * n <= tc; ti <= n} .<n-ti>. (
    hay: !BufN(hc),
    flen: int,
    pool: !BufN(pc),
    terms: !BufN(tc),
    n: int(n),
    ti: int(ti),
    first_pos: &int >> _
): bool =
    if ti >= n then
        true
    else let
        val op_c = bufn_get32(terms, 4 * ti)
        val toff = bufn_get32(terms, 4 * ti + 1)
        val tlen = bufn_get32(terms, 4 * ti + 2)
    in
        if op_c != 0 then
            match_line_all_left(hay, flen, pool, terms, n, ti + 1, first_pos)
        else let
            val pos = buf_find_sub(hay, flen, pool, toff, tlen)
        in
            if ilt(pos, 0) then
                false
            else let
                val () = if ilt(first_pos, 0) then first_pos := pos else ()
            in
                match_line_all_left(hay, flen, pool, terms, n, ti + 1, first_pos)
            end
        end
    end

fun match_line_checked{hc,pc,tc:nat}(
    hay: !BufN(hc),
    flen: int,
    pool: !BufN(pc),
    terms: !BufN(tc),
    nterms: int,
    first_pos: &int >> _
): bool = let
    val n = airlock_int(nterms)
in
    if n >= 0 then (
        if 16 * n <= bufn_capacity(terms) then
            match_line_all_left(hay, flen, pool, terms, n, 0, first_pos)
        else
            false
    ) else
        false
end

fun query_length{tc:nat}(terms: !BufN(tc)): int =
    if bufn_capacity(terms) >= 12 then
        bufn_get32(terms, 2)
    else
        0

fun push_matched_hit{nD1,tD1:nat}{tc:nat}(
    d: !DocOf(nD1, tD1),
    fid: int,
    path: !Buf,
    line: int,
    ls: int,
    le: int,
    terms: !BufN(tc),
    orig_col: int,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    hn: &int >> _,
    hfile: &int >> _,
    headed: &int >> _
): void = let
    val () =
        if ieq(headed, 0) then (
            push_header(hits, hmeta, hn, path, ~1);
            push_jump(hjump, fid, 0, 0);
            headed := 1
        ) else
            ()
    val qlen = query_length(terms)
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

fun get_col_offset{oc:nat}(omap: !BufN(oc), first_pos: int, ls: int): int = let
    val olen = idiv(bufn_len(omap), 4)
    val p = airlock_int(first_pos)
in
    (* first_pos = ~1: no match on this line, nothing to map. *)
    if ige(first_pos, 0) andalso ilt(first_pos, olen) then (
        if p >= 0 then (
            if 4 * p + 4 <= bufn_capacity(omap) then
                isub(bufn_get32(omap, p), ls)
            else
                first_pos
        ) else
            first_pos
    ) else
        first_pos
end

fun scan_one_line{nD1,tD1:nat}{pc,tc:nat}(
    d: !DocOf(nD1, tD1),
    fid: int,
    path: !Buf,
    line: int,
    nlines: int,
    pool: !BufN(pc),
    terms: !BufN(tc),
    nterms: int,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    hn: &int >> _,
    hfile: &int >> _,
    headed: &int >> _
): void = let
    val ls = doc_line_start(d, line)
    val le =
        if ilt(iadd(line, 1), nlines) then
            doc_line_start(d, iadd(line, 1))
        else
            doc_text_len(d)
    var fline = buf_make(SCAN_ONE_LINE_FLINE_INITIAL_BYTES)
    var omap = buf_make(SCAN_ONE_LINE_OMAP_INITIAL_BYTES)
    val () = fold_range_doc(d, ls, le, fline, omap)
    val flen = buf_len(fline)
    var first_pos: int = ~1
    val () = buf_index_var(fline)
    val matched = match_line_checked(fline, flen, pool, terms, nterms, first_pos)
    val () = buf_unindex_var(fline)
    val () = buf_index_var(omap)
    val orig_col = get_col_offset(omap, first_pos, ls)
    val () = buf_unindex_var(omap)
    val () = buf_free(fline)
    val () = buf_free(omap)
in
    if matched andalso ige(first_pos, 0) then
        push_matched_hit(
            d,
            fid,
            path,
            line,
            ls,
            le,
            terms,
            orig_col,
            hits,
            hmeta,
            hjump,
            hn,
            hfile,
            headed
        )
    else
        ()
end

(* left = nlines - line lines remain; each step scans one. *)
fun scan_doc_lines_left{nD1,tD1:nat}{k,pc,tc:nat} .<k>. (
    left: int(k),
    d: !DocOf(nD1, tD1),
    fid: int,
    path: !Buf,
    nlines: int,
    line: int,
    pool: !BufN(pc),
    terms: !BufN(tc),
    nterms: int,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    hn: &int >> _,
    hfile: &int >> _,
    headed: &int >> _
): void =
    if left = 0 then
        ()
    else if ige(hfile, MAX_HITS_PER_FILE) orelse ige(hn, MAX_SEARCH_HITS) then
        ()
    else let
        val () = scan_one_line(
            d,
            fid,
            path,
            line,
            nlines,
            pool,
            terms,
            nterms,
            hits,
            hmeta,
            hjump,
            hn,
            hfile,
            headed
        )
    in
        scan_doc_lines_left(
            left - 1,
            d,
            fid,
            path,
            nlines,
            iadd(line, 1),
            pool,
            terms,
            nterms,
            hits,
            hmeta,
            hjump,
            hn,
            hfile,
            headed
        )
    end

fun populate_doc_from_tab(doc: &Doc >> Doc, tab_text: !Buf): void =
    doc_insert(doc, buf_ptr(tab_text), buf_len(tab_text))

(* The matches of one loaded document: the rows it added (its header included). *)
fun match_doc{pc,tc:nat}(
    dd: Doc,
    path: !Buf,
    fid: int,
    pool: !BufN(pc),
    terms: !BufN(tc),
    nterms: int,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    hn: &int >> _
): int = let
    var hfile: int = 0
    var headed: int = 0
    val nlines = doc_nlines(dd)
    val () = scan_doc_lines_left(
        nlines,
        dd,
        fid,
        path,
        nlines,
        0,
        pool,
        terms,
        nterms,
        hits,
        hmeta,
        hjump,
        hn,
        hfile,
        headed
    )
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

implement ix_match_start(q) = let
    var pool = buf_make(IX_MATCH_SEARCH_POOL_INITIAL_BYTES)
    var terms = buf_make(IX_MATCH_SEARCH_TERMS_INITIAL_BYTES)
    val nterms = ix_query_parse(q, pool, terms)
in
    IxMatchRunOf(buf_index_open(pool), buf_index_open(terms), nterms, 0)
end

implement ix_match_free(run) = let
    val+ ~IxMatchRunOf(pool, terms, nterms, fid) = run
in
    bufn_free(pool);
    bufn_free(terms)
end

(* Files from fid on: an index the catalog does not admit is passed; one open in a tab is
   matched in its text; the first other one stops the walk with its request. *)
fun next_from{n,k,pc,tc:nat} .<k>. (
    left: int(k),
    pool: BufN(pc),
    terms: BufN(tc),
    nterms: int,
    fid: int,
    tabs: !Tabs,
    ixf: !IxFilesOf(n),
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
        IxMatchDone(IxMatchRunOf(pool, terms, nterms, fid))
    else if ige(hn, MAX_SEARCH_HITS) then let
        val () = is_partial := 1
    in
        IxMatchDone(IxMatchRunOf(pool, terms, nterms, fid))
    end else
        case+ ix_file_ix(ixf, fid) of
        | ~None_vt() => IxMatchDone(IxMatchRunOf(pool, terms, nterms, fid))
        | ~Some_vt(i) => let
                val state = ix_file_get(ixf, i, IX_F_STATE)
                val eligible = ine(state, 2) andalso bloom_check_terms(ixb, i, pool, terms, nterms)
            in
                if not(eligible) then
                    next_from(
                        left - 1,
                        pool,
                        terms,
                        nterms,
                        iadd(fid, 1),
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
                    val path = file_path(i, ixf, ixp)
                    var tab_text = buf_make(LOAD_MATCH_DOC_TAB_TEXT_INITIAL_BYTES)
                    val found = tabs_copy_doc_text(tabs, path, tab_text)
                in
                    if found > 0 then let
                        var doc: Doc = doc_open()
                        val () = populate_doc_from_tab(doc, tab_text)
                        val () = buf_free(tab_text)
                        val count =
                            match_doc(doc, path, i, pool, terms, nterms, hits, hmeta, hjump, hn)
                        val () = buf_free(path)
                        val () =
                            if igt(count, 0) then
                                nfiles_hit := iadd(nfiles_hit, 1)
                            else
                                ()
                    in
                        next_from(
                            left - 1,
                            pool,
                            terms,
                            nterms,
                            iadd(fid, 1),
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
                        IxMatchAsk(need, IxMatchRunOf(pool, terms, nterms, fid))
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
    if ile(nterms, 0) then
        IxMatchDone(IxMatchRunOf(pool, terms, nterms, count))
    else let
        val [k:int] left = airlock_int(isub(count, fid))
    in
        if left >= 0 then
            next_from(
                left,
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
end

implement ix_match_answer(run, a, ixf, ixp, hits, hmeta, hjump, hn, nfiles_hit) = let
    val+ ~IxMatchRunOf(pool, terms, nterms, fid) = run
in
    case+ ix_file_ix(ixf, fid) of
    | ~None_vt() => let
            val () = answer_free(a)
        in
            IxMatchRunOf(pool, terms, nterms, iadd(fid, 1))
        end
    | ~Some_vt(i) => let
            val path = file_path(i, ixf, ixp)
            var doc: Doc = doc_open()
            val ok = doc_load_read(doc, buffer_c_string(path), answer_note(a))
            val dd = doc
            val count = (
                if ok then
                    match_doc(dd, path, i, pool, terms, nterms, hits, hmeta, hjump, hn)
                else let
                    val () = doc_free(dd)
                in
                    0
                end
            ): int
            val () = buf_free(path)
            val () =
                if igt(count, 0) then
                    nfiles_hit := iadd(nfiles_hit, 1)
                else
                    ()
        in
            IxMatchRunOf(pool, terms, nterms, iadd(fid, 1))
        end
end

fun check_match_at{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, q: !Buf, qlen: int): bool = let
    var fbuf = buf_make(iadd(qlen, 1))
    var omap = buf_make(iadd(qlen, 1))
    val () = fold_range_doc(d, p, iadd(p, qlen), fbuf, omap)
    var qbuf = buf_make(iadd(qlen, 1))
    var qomap = buf_make(iadd(qlen, 1))
    val () = fold_range_buf(q, 0, qlen, qbuf, qomap)
    val fl = buf_len(fbuf)
    val ql = buf_len(qbuf)
    val () = buf_index_var(fbuf)
    val () = buf_index_var(qbuf)
    val pos = buf_find_sub(fbuf, fl, qbuf, 0, ql)
    val () = buf_unindex_var(qbuf)
    val () = buf_unindex_var(fbuf)
    val () = buf_free(fbuf)
    val () = buf_free(omap)
    val () = buf_free(qbuf)
    val () = buf_free(qomap)
in
    ige(pos, 0)
end

(* A match start is a document position, never below 0 (a fold of a start before
   the text matches nothing); ~1 stays "no match". *)
fun found_at(p: int): [r:int | r >= ~1] int(r) = let
    val v = airlock_int(p)
in
    if v >= 0 then v else ~1
end

(* left = dlen - qlen - p + 1 start positions remain; each step tries one. *)
fun find_fwd_left{nD1,tD1:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(nD1, tD1),
    p: int,
    q: !Buf,
    qlen: int
): [r:int | r >= ~1] int(r) =
    if left = 0 then
        ~1
    else if check_match_at(d, p, q, qlen) then
        found_at(p)
    else
        find_fwd_left(left - 1, d, iadd(p, 1), q, qlen)

(* left = p + 1 start positions remain (p down to 0). *)
fun find_bwd_left{nD1,tD1:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(nD1, tD1),
    p: int,
    q: !Buf,
    qlen: int
): [r:int | r >= ~1] int(r) =
    if left = 0 then
        ~1
    else if check_match_at(d, p, q, qlen) then
        found_at(p)
    else
        find_bwd_left(left - 1, d, isub(p, 1), q, qlen)

(* No start position left to try (from_pos past the last possible start, or
   below 0 going backwards) is an empty range: no match, ~1. *)
fun find_sub_doc{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    dlen: int,
    from_pos: int,
    q: !Buf,
    qlen: int,
    dir: int
): [r:int | r >= ~1] int(r) =
    if igt(dir, 0) then let
        val k = airlock_int(iadd(isub(isub(dlen, qlen), from_pos), 1))
    in
        if k > 0 then
            find_fwd_left(k, d, from_pos, q, qlen)
        else
            ~1
    end else let
        val k = airlock_int(iadd(from_pos, 1))
    in
        if k > 0 then
            find_bwd_left(k, d, from_pos, q, qlen)
        else
            ~1
    end

implement ix_doc_find(d, q, from_pos, dir) = let
    val dlen = doc_text_len(d)
    val qlen = buf_len(q)
in
    if ilt(dlen, qlen) orelse ieq(qlen, 0) then
        ~1
    else
        find_sub_doc(d, dlen, from_pos, q, qlen, dir)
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
