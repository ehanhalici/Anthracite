(* Newlines in [j, en), j < en: the bytes read are below en <= t, and the bytes left (en - j) are
   the measure. The count so far is at most the bytes passed (cnt <= j), so one more fits below
   the text length, a size. *)
fun count_edit_nls_in{n,t:nat}{e:nat | e <= t}{j,c:nat | c <= j; j < e} .<e-j>. (
    d: !DocOf(n, t),
    j: int(j),
    en: int(e),
    cnt: int(c)
):<!ntm> [r:nat | r <= c + e - j] int(r) = let
    prval () = doc_bounds(d)
    val b = doc_byte_at(d, j)
    val j1 = arith_add(j, 1)
in
    if b = 10 then (
        if j1 < en then
            count_edit_nls_in(d, j1, en, arith_add(cnt, 1))
        else
            arith_add(cnt, 1)
    ) else if j1 < en then
        count_edit_nls_in(d, j1, en, cnt)
    else
        cnt
end

fn count_edit_nls{n,t:nat}{e:nat | e <= t}{j:nat}(
    d: !DocOf(n, t),
    j: int(j),
    en: int(e)
):<!ntm> [r:nat | r <= e] int(r) =
    if j < en then
        count_edit_nls_in(d, j, en, 0)
    else
        0

(* The line walks below run over the line table [cur, n) of n <= DOC_LINE_MAX lines: the lines
   left (n - cur) are the measure, and cur + 1 <= n fits. *)
fun shift_lines_inplace{nD1,tD1:nat}{c,nl:nat | c <= nl; nl <= DOC_LINE_MAX} .<nl-c>. (
    d: !DocOf(nD1, tD1),
    cur: int(c),
    n: int(nl),
    delta: DocDelta
):<1> void =
    if cur >= n then
        ()
    else let
        val st = doc_line_start(d, cur)
        val () = d_line_set(d, cur, arith_add(st, delta))
    in
        shift_lines_inplace(d, arith_add(cur, 1), n, delta)
    end

(* The rebuilt table dst has the room for its new_n lines (lines_apply_splice), so the walks below
   store their words proven. *)
fun copy_keep_lines{nD1,tD1:nat}{m,c,nl:nat | c <= nl; nl <= DOC_LINE_MAX; 4 * nl <= m} .<nl-c>. (
    d: !DocOf(nD1, tD1),
    dst: !BufN(m),
    cur: int(c),
    n: int(nl)
):<1> void =
    if cur >= n then
        ()
    else let
        val st = doc_line_start(d, cur)
        val () = line_word_set(dst, cur, st)
    in
        copy_keep_lines(d, dst, arith_add(cur, 1), n)
    end

(* Every newline at j in [j, en), j < en, starts a line at j + 1: its word goes to cur_idx. The
   scan places the left newlines count_edit_nls counted in the same range (left > 0) and stops
   after the last one, so the lines it writes stay below c + a, the new line count at most
   (lines_apply_splice: keep + added <= new_n <= DOC_LINE_MAX). *)
fun scan_add_edit_nls_in
    {n,t:nat}
    {e:nat | e <= t}
    {j,c:nat | j < e}
    {a:pos | c + a <= DOC_LINE_MAX}
    {m:nat | 4 * (c + a) <= m}
    .<e-j>.
(
    d: !DocOf(n, t),
    j: int(j),
    en: int(e),
    dst: !BufN(m),
    cur_idx: int(c),
    left: int(a)
):<1> [r:nat | r <= c + a] int(r) = let
    prval () = doc_bounds(d)
    val b = doc_byte_at(d, j)
    val j1 = arith_add(j, 1)
in
    if b = 10 then let
        val () = line_word_set(dst, cur_idx, j1)
        val c1 = arith_add(cur_idx, 1)
        val a1 = arith_sub(left, 1)
    in
        if j1 < en then (
            if a1 > 0 then
                scan_add_edit_nls_in(d, j1, en, dst, c1, a1)
            else
                c1
        ) else
            c1
    end else if j1 < en then
        scan_add_edit_nls_in(d, j1, en, dst, cur_idx, left)
    else
        cur_idx
end

fun scan_add_edit_nls
    {n,t:nat}
    {e:nat | e <= t}
    {j,c,a:nat | c + a <= DOC_LINE_MAX}
    {m:nat | 4 * (c + a) <= m}
(
    d: !DocOf(n, t),
    j: int(j),
    en: int(e),
    dst: !BufN(m),
    cur_idx: int(c),
    left: int(a)
):<1> [r:nat | r <= c + a] int(r) =
    if j < en then (
        if left > 0 then
            scan_add_edit_nls_in(d, j, en, dst, cur_idx, left)
        else
            cur_idx
    ) else
        cur_idx

(* The old lines [cur, n) go to cur_idx on: the last index written is below
   ci + nl - c <= DOC_LINE_MAX, the new line count. *)
fun copy_tail_shifted
    {nD1,tD1:nat}
    {c,nl,ci:nat | c <= nl; nl <= DOC_LINE_MAX; ci + nl - c <= DOC_LINE_MAX}
    {m:nat | 4 * (ci + nl - c) <= m}
    .<nl-c>.
(
    d: !DocOf(nD1, tD1),
    cur: int(c),
    n: int(nl),
    dst: !BufN(m),
    cur_idx: int(ci),
    delta: DocDelta
):<1> void =
    if cur >= n then
        ()
    else let
        val st = doc_line_start(d, cur)
        val () = line_word_set(dst, cur_idx, arith_add(st, delta))
    in
        copy_tail_shifted(d, arith_add(cur, 1), n, dst, arith_add(cur_idx, 1), delta)
    end

(* The lines [keep, tail) are replaced: keep <= tail <= old_n. *)
fun lines_apply_splice
    {n,t:nat}
    {e:nat | e <= t}
    {a:nat}
    {k,l,nl:nat | k <= l; l <= nl; nl <= DOC_LINE_MAX}
    {ad:nat | ad <= SZ_MAX}
(
    d: !DocOf(n, t),
    keep: int(k),
    tail: int(l),
    old_n: int(nl),
    added: int(ad),
    delta: DocDelta,
    at: int(a),
    en: int(e)
):<1> void = let
    prval () = doc_bounds(d)
    val deleted = arith_sub(tail, keep)
    val new_n = arith_sub(arith_add(old_n, added), deleted)
in
    if new_n <= DOC_LINE_LIMIT then let
        val new_b = bufn_make(max(4096, arith_mul(arith_add(new_n, 4), 4)))
        val () = copy_keep_lines(d, new_b, 0, keep)
        val after_nl = scan_add_edit_nls(d, at, en, new_b, keep, added)
        val () = copy_tail_shifted(d, tail, old_n, new_b, after_nl, delta)
        val () = bufn_set_len(new_b, arith_mul(new_n, 4))
    in
        d_lines_replace(d, buf_index_close(new_b))
    end else
        lines_outside_capacity()
end

fun lines_apply_range{n,t:nat}{e:nat | e <= t}{a:nat | a <= t}{nl:pos | nl <= DOC_LINE_MAX}(
    d: !DocOf(n, t),
    old_n: int(nl),
    at: int(a),
    oldlen: Sz,
    newlen: Sz,
    en: int(e)
):<1> void = let
    prval () = doc_bounds(d)
    val delta = arith_sub(newlen, oldlen)
    val l0 = line_of_n(d, old_n, at)
    val keep = find_keep_lines(d, at, l0, old_n)
    val max_del = arith_add(at, oldlen)
    val tail = find_tail_line(d, max_del, keep, old_n)
    val added = count_edit_nls(d, at, en)
    val deleted = arith_sub(tail, keep)
in
    if deleted = 0 andalso added = 0 then (
        if delta <> 0 then
            shift_lines_inplace(d, tail, old_n, delta)
        else
            ()
    ) else
        lines_apply_splice(d, keep, tail, old_n, added, delta, at, en)
end

implement lines_apply_edit(d, at, oldlen, newlen) = let
    prval () = doc_bounds(d)
    val old_n = d_nlines(d)
in
    if old_n <= 0 then
        rebuild_lines(d)
    else
        lines_apply_range(d, old_n, at, oldlen, newlen, arith_add(at, newlen))
end

fn node_get{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> NodeRec(n) =
    case+ d of
    | @DOC(s) => let
            val row = nodes_get(s.nodes, i)
        in
            fold@(d);
            row
        end

fn node_set{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), row: NodeRec(n)):<!ntm,!wrt> void =
    case+ d of
    | @DOC(s) => let
            val () = nodes_set(s.nodes, i, row)
        in
            fold@(d)
        end

implement kind_of(n) =
    case+ n of
    | 1 => KPara
    | 2 => KH1
    | 3 => KH2
    | 4 => KH3
    | 5 => KH4
    | 6 => KH5
    | 7 => KH6
    | 8 => KUl
    | 9 => KOl
    | 10 => KLi
    | 11 => KQuote
    | 12 => KCode
    | 13 => KHr
    | 14 => KTable
    | 15 => KText
    | 16 => KWiki
    | 17 => KEmbed
    | 18 => KTag
    | 19 => KTask
    | 20 => KFn
    | 21 => KFndef
    | 22 => KHigh
    | 23 => KMath
    | 24 => KMathb
    | 25 => KFm
    | 26 => KImage
    | 27 => KTd
    | 28 => KBold
    | 29 => KItalic
    | 30 => KStrike
    | 31 => KLink
    | 32 => KMark
    | 33 => KRaw
    | 34 => KInfo
    | 35 => KEscape
    | 36 => KCodeSpan
    | 37 => KUrl
    | 38 => KHtmlBlock
    | 39 => KHtmlInline
    | 40 => KBreak
    | 41 => KComment
    | 42 => KBlockId
    | 43 => KCallout
    | 44 => KCalloutHead
    | 45 => KTableRow
    | 46 => KTableCell
    | 47 => KTableDelim
    | 48 => KLinkDest
    | 49 => KLinkTitle
    | 50 => KWikiTarget
    | 51 => KWikiHeading
    | 52 => KWikiBlock
    | 53 => KWikiAlias
    | 54 => KFnInline
    | 55 => KMathBlock
    | 90 => KDirective
    | _ => KNone
