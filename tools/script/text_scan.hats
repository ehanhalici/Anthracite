(* Static-position scanners over an owned file buffer. b holds m bytes inside
   its capacity n, every position is an index <= m, so each byte read below is
   proven in range by the type checker. Inputs larger than the limit are
   rejected by the callers before any scan starts. *)
macdef SCRIPT_TOOL_INPUT_LIMIT = 67108864

fun scan_find{n,m,p:nat | p <= m; m <= n} .<m-p>. (
    b: !BufN(n),
    m: int(m),
    p: int(p),
    ch: int
): [q:nat | p <= q; q <= m] int(q) =
    if p < m then (
        if ieq(bufn_get(b, p), ch) then
            p
        else
            scan_find(b, m, p + 1, ch)
    ) else
        p

fun scan_blank{n,m,p:nat | p <= m; m <= n} .<m-p>. (
    b: !BufN(n),
    m: int(m),
    p: int(p)
): [q:nat | p <= q; q <= m] int(q) =
    if p < m then (let
        val c = bufn_get(b, p)
    in
        if ieq(c, 32) orelse ieq(c, 9) orelse ieq(c, 13) then
            scan_blank(b, m, p + 1)
        else
            p
    end) else
        p

fun hex_digit(c: int): int =
    if ige(c, 48) andalso ile(c, 57) then
        isub(c, 48)
    else if ige(c, 65) andalso ile(c, 70) then
        isub(c, 55)
    else if ige(c, 97) andalso ile(c, 102) then
        isub(c, 87)
    else
        ~1

fun scan_hex{n,m,p:nat | p <= m; m <= n} .<m-p>. (
    b: !BufN(n),
    m: int(m),
    p: int(p),
    value: int
): [q:nat | p <= q; q <= m] @(int, int(q)) =
    if p < m then let
        val digit = hex_digit(bufn_get(b, p))
    in
        if ilt(digit, 0) then
            @(value, p)
        else if igt(value, 134217727) then
            @(~1, p)
        else
            scan_hex(b, m, p + 1, iadd(imul(value, 16), digit))
    end else
        @(value, p)

(* The byte at p, or 0 past the end of the scanned text (end-of-text sentinel). *)
fun scan_byte{n,m,p:nat | m <= n}(b: !BufN(n), m: int(m), p: int(p)): int =
    if p < m then bufn_get(b, p) else 0

fun token_delim(c: int): bool =
    ieq(c, 32) orelse ieq(c, 9) orelse ieq(c, 13) orelse ieq(c, 35) orelse ieq(c, 59)

fun token_match{n,p,i,k:nat | p + k <= n; i <= k} .<k-i>. (
    b: !BufN(n),
    p: int(p),
    token: string,
    i: int(i),
    k: int(k)
): bool =
    if i < k then (
        if ieq(bufn_get(b, p + i), c_str_byte(token, i)) then
            token_match(b, p, token, i + 1, k)
        else
            false
    ) else
        true

(* token at p inside the text [0, e): followed by a delimiter or by the end. *)
fun scan_token{n,e,p:nat | p <= e; e <= n}(
    b: !BufN(n),
    e: int(e),
    p: int(p),
    token: string
): bool = let
    val [k:int] k = airlock_int(c_strlen(token))
in
    if k < 0 then let
        val () = println!("event=script_scan status=rejected reason=negative_token_length")
    in
        anth_die_bool()
    end else if p + k > e then
        false
    else if p + k < e then (
        if token_delim(bufn_get(b, p + k)) then
            token_match(b, p, token, 0, k)
        else
            false
    ) else
        token_match(b, p, token, 0, k)
end

(* Word i of an owned table: the table grows to hold it first, so the store is proven. *)
fun word_put(b: &Buf >> Buf, i: int, v: int): void = let
    val k = airlock_int(i)
in
    if k >= 0 then let
        val () = buf_index_var(b)
        val () = bufn_reserve(b, 4 * k + 4)
        val () = bufn_set32(b, k, v)
    in
        buf_unindex_var(b)
    end else let
        val () = println!("event=script_scan status=rejected reason=negative_word_index")
    in
        anth_die_void()
    end
end
