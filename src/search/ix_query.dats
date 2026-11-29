#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef IX_QUERY_PARSE_OMAP_INITIAL_BYTES = 64

staload "mem.sats"
staload "os/cstr.sats"
staload "airlock.sats"
staload "search/ix_fold.sats"
staload "search/ix_query.sats"

implement qop_code(qop) =
    case+ qop of
    | QPlain() => 0
    | QTag() => 1
    | QWiki() => 2
    | QHeading() => 3
    | QFile() => 4
    | QTask() => 5
    | QCode() => 6

implement qop_of(code) =
    if code = 1 then
        QTag()
    else if code = 2 then
        QWiki()
    else if code = 3 then
        QHeading()
    else if code = 4 then
        QFile()
    else if code = 5 then
        QTask()
    else if code = 6 then
        QCode()
    else
        QPlain()

#include "search/private/ix_words/ix_push32.hats"

#include "search/private/ix_query/skip_whitespace.hats"

fun scan_quote{c,n,p:nat | p <= n; n <= c} .<n-p>. (
    q: !BufN(c),
    n: int(n),
    p: int(p)
): [r:int | p <= r; r <= n] int(r) =
    if p < n then (
        if ine(bufn_get(q, p), CHAR_QUOTE) then
            scan_quote(q, n, p + 1)
        else
            p
    ) else
        p

fun scan_word{c,n,p:nat | p <= n; n <= c} .<n-p>. (
    q: !BufN(c),
    n: int(n),
    p: int(p)
): [r:int | p <= r; r <= n] int(r) =
    if p < n then (
        if igt(bufn_get(q, p), CHAR_SPACE) then
            scan_word(q, n, p + 1)
        else
            p
    ) else
        p

fun matches_ascii_tail{c,p,s,i:nat | p + s <= c; i <= s} .<s-i>. (
    q: !BufN(c),
    p: int(p),
    s: int(s),
    i: int(i),
    text: string
): bool =
    if i < s then
        ieq(bufn_get(q, p + i), c_str_byte(text, i))
            andalso matches_ascii_tail(q, p, s, i + 1, text)
    else
        true

(* position and the text length are lifted once; the guards prove position +
   size <= limit <= capacity before any byte is read. *)
fun matches_ascii{c:nat}(q: !BufN(c), position: int, limit: int, text: string): bool = let
    val p = airlock_int(position)
    val l = airlock_int(limit)
    val s = airlock_int(c_strlen(text))
in
    if p >= 0 then (
        if s >= 0 then (
            if p + s <= l then (
                if l <= bufn_capacity(q) then
                    matches_ascii_tail(q, p, s, 0, text)
                else
                    false
            ) else
                false
        ) else
            false
    ) else
        false
end

(* The prefix text (s bytes) is read only when p + s <= n; the result is the
   position after the prefix, or p itself when it does not match. *)
fun prefix_end{c,p,n,s:nat | p <= n; n <= c}(
    q: !BufN(c),
    p: int(p),
    n: int(n),
    text: string,
    s: int(s)
): [r:int | p <= r; r <= n] int(r) =
    if p + s <= n then (
        if matches_ascii_tail(q, p, s, 0, text) then
            p + s
        else
            p
    ) else
        p

fun detect_file_task_code{c,p,n:nat | p <= n; n <= c}(
    q: !BufN(c),
    p: int(p),
    n: int(n)
): [r:int | p <= r; r <= n] @(QOp, int(r)) = let
    val a = prefix_end(q, p, n, "file:", 5)
in
    if a > p then
        @(QFile(), a)
    else let
        val b = prefix_end(q, p, n, "task:", 5)
    in
        if b > p then
            @(QTask(), b)
        else let
            val c1 = prefix_end(q, p, n, "code:", 5)
        in
            if c1 > p then @(QCode(), c1) else @(QPlain(), p)
        end
    end
end

fun detect_query_operator{c,p,n:nat | p <= n; n <= c}(
    q: !BufN(c),
    p: int(p),
    n: int(n)
): [r:int | p <= r; r <= n] @(QOp, int(r)) = let
    val a = prefix_end(q, p, n, "#", 1)
in
    if a > p then
        @(QTag(), a)
    else let
        val b = prefix_end(q, p, n, "[[", 2)
    in
        if b > p then
            @(QWiki(), b)
        else let
            val c1 = prefix_end(q, p, n, "h:", 2)
        in
            if c1 > p then
                @(QHeading(), c1)
            else
                detect_file_task_code(q, p, n)
        end
    end
end

fun task_status_code{c:nat}(pool: !BufN(c), offset: int, size: int): int =
    if ieq(size, c_strlen("todo")) andalso matches_ascii(pool, offset, iadd(offset, size), "todo")
    then
        1
    else if ieq(size, c_strlen("done"))
        andalso matches_ascii(pool, offset, iadd(offset, size), "done")
    then
        2
    else
        0

(* The pool is the term text being built: it is viewed through its capacity
   only for this read. *)
fun pool_task_status(pool: &Buf >> _, offset: int, size: int): int = let
    val () = buf_index_var(pool)
    val code = task_status_code(pool, offset, size)
    val () = buf_unindex_var(pool)
in
    code
end

fun is_qop_task(qop: QOp): bool =
    case+ qop of
    | QTask() => true
    | QPlain() => false
    | QTag() => false
    | QWiki() => false
    | QHeading() => false
    | QFile() => false
    | QCode() => false

fun append_query_term{c,s,f:nat | f <= c}(
    q: !BufN(c),
    start: int(s),
    finish: int(f),
    operator: QOp,
    pool: &Buf >> _,
    terms: &Buf >> _,
    omap: &Buf >> _
): void =
    if start < finish then let
        val offset = buf_len(pool)
        val () = fold_range_bufn(q, start, finish, pool, omap)
        val size = isub(buf_len(pool), offset)
        val auxiliary =
            if is_qop_task(operator) then
                pool_task_status(pool, offset, size)
            else
                0
        val () = ix_push32(terms, qop_code(operator))
        val () = ix_push32(terms, offset)
        val () = ix_push32(terms, size)
    in
        ix_push32(terms, auxiliary)
    end else
        ()

fun parse_quoted_term{c,n,p:nat | p < n; n <= c}(
    q: !BufN(c),
    p: int(p),
    n: int(n),
    pool: &Buf >> _,
    terms: &Buf >> _,
    omap: &Buf >> _
): [r:int | p < r; r <= n] int(r) = let
    val start = p + 1
    val finish = scan_quote(q, n, start)
    val () = append_query_term(q, start, finish, QPlain(), pool, terms, omap)
in
    if finish < n then finish + 1 else finish
end

(* An operator prefix never reaches past n (matches_ascii), and the word after
   it starts at a non-blank byte or an operator, so the term consumes a byte. *)
fun parse_unquoted_term{c,n,p:nat | p < n; n <= c}(
    q: !BufN(c),
    p: int(p),
    n: int(n),
    pool: &Buf >> _,
    terms: &Buf >> _,
    omap: &Buf >> _
): [r:int | p < r; r <= n] int(r) = let
    val @(operator, start) = detect_query_operator(q, p, n)
    val finish = scan_word(q, n, start)
    val () = append_query_term(q, start, finish, operator, pool, terms, omap)
in
    if finish > p then finish else p + 1
end

fun parse_term{c,n,p:nat | p < n; n <= c}(
    q: !BufN(c),
    p: int(p),
    n: int(n),
    pool: &Buf >> _,
    terms: &Buf >> _,
    omap: &Buf >> _
): [r:int | p < r; r <= n] int(r) =
    if ieq(bufn_get(q, p), CHAR_QUOTE) then
        parse_quoted_term(q, p, n, pool, terms, omap)
    else
        parse_unquoted_term(q, p, n, pool, terms, omap)

(* left bounds the bytes still to parse (n - p); every term consumes at least
   one byte. *)
fun parse_loop_left{c,n,p,k,t:nat | p <= n; n <= c; t <= 8} .<k>. (
    left: int(k),
    q: !BufN(c),
    p: int(p),
    n: int(n),
    cnt: int(t),
    pool: &Buf >> _,
    terms: &Buf >> _,
    omap: &Buf >> _
): [r:nat | r <= 8] int(r) =
    if left = 0 then
        cnt
    else if cnt >= 8 then
        cnt
    else if p >= n then
        cnt
    else let
        val p0 = skip_ws(q, n, p)
    in
        if p0 >= n then
            cnt
        else let
            val cur_terms = buf_len(terms)
            val p1 = parse_term(q, p0, n, pool, terms, omap)
            val added = (if igt(buf_len(terms), cur_terms) then 1 else 0): [a:nat | a <= 1] int(a)
        in
            parse_loop_left(left - 1, q, p1, n, cnt + added, pool, terms, omap)
        end
    end

fun parse_checked{c:nat}(
    q: !BufN(c),
    pool: &Buf >> _,
    terms: &Buf >> _,
    omap: &Buf >> _
): [r:nat | r <= 8] int(r) = let
    val n = bufn_len(q)
in
    parse_loop_left(n, q, 0, n, 0, pool, terms, omap)
end

fun parse_open{c:nat}(q: !BufN(c), pool: &Buf >> _, terms: &Buf >> _): [r:nat | r <= 8] int(r) = let
    var omap = buf_make(IX_QUERY_PARSE_OMAP_INITIAL_BYTES)
    val cnt = parse_checked(q, pool, terms, omap)
    val () = buf_free(omap)
in
    cnt
end

(* The query is parsed from an owned copy indexed by its capacity: the length
   is checked once against it, every byte read after that is proven. *)
implement ix_query_parse(q, pool, terms) = let
    val n = buf_len(q)
    val () = buf_clear(pool)
    val () = buf_clear(terms)
    var copy = buf_make(n)
    val () = buf_append_at(copy, q, 0, n)
    val () = buf_index_var(copy)
    val cnt = parse_open(copy, pool, terms)
    val () = buf_unindex_var(copy)
    val () = buf_free(copy)
in
    cnt
end
