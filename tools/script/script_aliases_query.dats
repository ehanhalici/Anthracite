#include "script_compile_internal.hats"

fun alias_equal{n,k,p,l,i:nat | p + l <= n; l <= k; i <= l} .<l-i>. (
    q: !BufN(n),
    name: !BufN(k),
    p: int(p),
    i: int(i),
    l: int(l)
): bool =
    if i < l then (
        if ieq(bufn_get(q, p + i), bufn_get(name, i)) then
            alias_equal(q, name, p, i + 1, l)
        else
            false
    ) else
        true

(* The query token occupies s bytes at p; the first alias with that exact name wins. *)
fun alias_find{c,n,p,s:nat | p + s <= n} .<c>. (
    list: !AliasList(c),
    q: !BufN(n),
    p: int(p),
    s: int(s)
): [r:int | r >= ~1] int(r) =
    case+ list of
    | AliasNil() => ~1
    | AliasCons(code, name, l, rest) =>
        if l = s then (
            if alias_equal(q, name, p, 0, l) then
                code
            else
                alias_find(rest, q, p, s)
        ) else
            alias_find(rest, q, p, s)

fun name_end{n,e,p:nat | p <= e; e <= n} .<e-p>. (
    b: !BufN(n),
    e: int(e),
    p: int(p)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if token_delim(bufn_get(b, p)) then
            p
        else
            name_end(b, e, p + 1)
    ) else
        p

implement script_aliases_find_at(aliases, b, e, p) = let
    val+ ScriptAliases(list) = aliases
    val q = name_end(b, e, p)
in
    alias_find(list, b, p, q - p)
end

fun find_in_slice(aliases: !ScriptAliases, s: &Buf >> Buf): [r:int | r >= ~1] int(r) = let
    val () = buf_index_var(s)
    val e = bufn_len(s)
    val code = script_aliases_find_at(aliases, s, e, 0)
    val () = buf_unindex_var(s)
in
    code
end

implement script_aliases_find(aliases, b, p, en) = let
    var s: Buf = slice_copy(b, p, en)
    val code = find_in_slice(aliases, s)
    val () = buf_free(s)
in
    code
end

fun alias_contains{c:nat} .<c>. (list: !AliasList(c), code: int): bool =
    case+ list of
    | AliasNil() => false
    | AliasCons(found, name, l, rest) =>
        if ieq(found, code) then
            true
        else
            alias_contains(rest, code)

implement script_aliases_contains(aliases, code) = let
    val+ ScriptAliases(list) = aliases
in
    alias_contains(list, code)
end
