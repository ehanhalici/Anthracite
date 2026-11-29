staload "mem.sats"

typedef ScriptSourceRange = @{
    first = int,
    last = int,
    field = int,
    valid = bool
}

typedef ScriptSourceCounts = @{
    valid = bool,
    rows = int,
    total = int
}

(* Alias names are owned copies (capacity k holds the l name bytes), so a
   lookup compares them with proven offsets. The list index is its length. *)
datavtype AliasList(int) =
    | AliasNil(0)
    | {c,k,l:nat | l <= k} AliasCons(c + 1) of ([x:nat] int(x), BufN(k), int(l), AliasList(c))

datavtype ScriptAliases =
    {c:nat} ScriptAliases of AliasList(c)

fun script_source_range(b: !Buf, p: int, en: int): ScriptSourceRange
fun script_source_tag(b: !Buf, p: int, en: int): [t:int | t >= ~1] int(t)
fun script_aliases_read(path: string): Option_vt(ScriptAliases)
fun script_aliases_dispose(aliases: ScriptAliases): void
(* The code of the alias named by the token at p inside the text [0, en) of b, or ~1 when no alias has that name; never below ~1. *)
fun script_aliases_find(aliases: !ScriptAliases, b: !Buf, p: int, en: int): [r:int | r >= ~1] int(r)
fun script_aliases_contains(aliases: !ScriptAliases, code: int): bool
fun script_source_compile(aliases: !ScriptAliases, path: string, output: string): bool
fun script_extensions_compile(aliases: !ScriptAliases, path: string, output: string): bool
fun script_extensions_source{n:nat}(
    aliases: !ScriptAliases,
    b: !BufN(n),
    rows: &Buf >> Buf,
    tags: &Buf >> Buf
): ScriptSourceCounts
fun script_extensions_write(
    rows: &Buf >> Buf,
    tags: &Buf >> Buf,
    count: int,
    total: int,
    path: string
): bool
(* The code of the alias named by the token at p inside the text [0, e) of b, or ~1 when no alias has that name; never below ~1. *)
fun script_aliases_find_at{n,e,p:nat | p <= e; e <= n}(
    aliases: !ScriptAliases,
    b: !BufN(n),
    e: int(e),
    p: int(p)
): [r:int | r >= ~1] int(r)
