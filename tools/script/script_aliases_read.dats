#include "script_compile_internal.hats"
staload "os/files.sats"
staload "os/cstr.sats"

datavtype AliasScan =
      AliasScanFailed
    | {c:nat} AliasScanned of AliasList(c)

fun alias_free{c:nat} .<c>. (list: AliasList(c)): void =
    case+ list of
    | ~AliasNil() => ()
    | ~AliasCons(code, name, l, rest) => let
            val () = bufn_free(name)
        in
            alias_free(rest)
        end

fun alias_reverse{a,r:nat} .<a>. (acc: AliasList(a), rest: AliasList(r)): AliasList(a + r) =
    case+ acc of
    | ~AliasNil() => rest
    | ~AliasCons(code, name, l, more) => alias_reverse(more, AliasCons(code, name, l, rest))

fun name_stop{n,e,p:nat | p <= e; e <= n} .<e-p>. (
    b: !BufN(n),
    e: int(e),
    p: int(p)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if token_delim(bufn_get(b, p)) then
            p
        else
            name_stop(b, e, p + 1)
    ) else
        p

fun alias_copy{n,k,p,i,l:nat | p + l <= n; i <= l; l <= k} .<l-i>. (
    src: !BufN(n),
    dst: !BufN(k),
    p: int(p),
    i: int(i),
    l: int(l)
): void =
    if i < l then let
        val () = bufn_set(dst, i, bufn_get(src, p + i))
    in
        alias_copy(src, dst, p, i + 1, l)
    end else
        ()

fun alias_push{c,n,p,l,x:nat | p + l <= n}(
    b: !BufN(n),
    p: int(p),
    l: int(l),
    code: int(x),
    rest: AliasList(c)
): AliasList(c + 1) = let
    val dst = bufn_make{l + 1}(l + 1)
    val () = alias_copy(b, dst, p, 0, l)
in
    AliasCons(code, dst, l, rest)
end

(* "sc ; short ; long ; ..." : the short tag is the key, the long name is stored. *)
fun alias_named{n,e,s,a:nat | s <= e; e <= n}(
    b: !BufN(n),
    e: int(e),
    at: int(s),
    acc: AliasList(a)
): AliasScan = let
    val code = airlock_int(source_tag(b, e, at))
    val semi = scan_find(b, e, at, 59)
in
    if code < 0 then let
        val () = alias_free(acc)
    in
        AliasScanFailed()
    end else if semi < e then let
        val name = scan_blank(b, e, semi + 1)
        val last = name_stop(b, e, name)
    in
        AliasScanned(alias_push(b, name, last - name, code, acc))
    end else let
        val () = alias_free(acc)
    in
        AliasScanFailed()
    end
end

fun alias_row{n,e,p,a:nat | p <= e; e <= n}(
    b: !BufN(n),
    e: int(e),
    p: int(p),
    acc: AliasList(a)
): AliasScan =
    if not(scan_token(b, e, p, "sc")) then
        AliasScanned(acc)
    else let
        val semi = scan_find(b, e, p, 59)
    in
        if semi < e then
            alias_named(b, e, scan_blank(b, e, semi + 1), acc)
        else let
            val () = alias_free(acc)
        in
            AliasScanFailed()
        end
    end

fun alias_lines{n,m,p,a:nat | p <= m; m <= n} .<m-p>. (
    b: !BufN(n),
    m: int(m),
    p: int(p),
    acc: AliasList(a)
): AliasScan =
    if p < m then let
        val finish = scan_find(b, m, p, 10)
        val start = scan_blank(b, finish, p)
    in
        case+ alias_row(b, finish, start, acc) of
        | ~AliasScanFailed() => AliasScanFailed()
        | ~AliasScanned(more) =>
            if finish < m then
                alias_lines(b, m, finish + 1, more)
            else
                AliasScanned(more)
    end else
        AliasScanned(acc)

fun alias_nonempty{c:nat}(list: !AliasList(c)): bool =
    case+ list of
    | AliasNil() => false
    | AliasCons(code, name, l, rest) => true

fun alias_finish(scan: AliasScan): Option_vt(ScriptAliases) =
    case+ scan of
    | ~AliasScanFailed() => None_vt()
    | ~AliasScanned(list) => let
            val ordered = alias_reverse(list, AliasNil())
        in
            if alias_nonempty(ordered) then
                Some_vt(ScriptAliases(ordered))
            else let
                val () = alias_free(ordered)
            in
                None_vt()
            end
        end

fun alias_from_text{n:nat}(b: !BufN(n)): Option_vt(ScriptAliases) = let
    val m = bufn_len(b)
in
    if m > SCRIPT_TOOL_INPUT_LIMIT then
        None_vt()
    else
        alias_finish(alias_lines(b, m, 0, AliasNil()))
end

implement script_aliases_read(path) =
    case+ text_file_read(path) of
    | ~TextFileError(code) => None_vt()
    | ~TextFile(b0) => let
            val b = buf_index_open(b0)
            val result = alias_from_text(b)
            val () = bufn_free(b)
        in
            result
        end

implement script_aliases_dispose(aliases) = let
    val+ ~ScriptAliases(list) = aliases
in
    alias_free(list)
end
