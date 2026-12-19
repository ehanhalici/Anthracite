#include "data_text/script/script_internal.hats"
#include "foundation/sorted_search.hats"

(* The row whose range holds cp, ~1 when none does: the rows are sorted by their ranges. *)
fn search{n,m:nat | n <= SCRIPT_EXTENSIONS_ROWS_MAX}{l:addr}(
    rows: !ScriptExtensionRows(l, n, m),
    count: int(n),
    cp: int
):<1> [i:int | ~1 <= i; i < n] int(i) = let
    stadef fit = lam (k: int) => ROWS_HELD(k, n)

    implement bsearch_rows$order<ScriptExtensionRows(l,n,m),int(n)><fit> {j,i}(
        pf | rows,
        held,
        i,
        x
    ) = let
        prval ROWS_HELD() = pf
        val row = ext_row{n,m}(rows, i)
    in
        sorted_order_span(x, row.first, row.last)
    end
in
    bsearch_rows<ScriptExtensionRows(l,n,m),int(n)><fit> {n}(
        ROWS_HELD() | rows,
        count,
        cp,
        0,
        count
    )
end

(* The set of cp: its row's tag span, or the singleton of its script. *)
fn set_of{n,m:nat | n <= SCRIPT_EXTENSIONS_ROWS_MAX; m <= SCRIPT_EXTENSIONS_TAGS_MAX}{l:addr}(
    rows: !ScriptExtensionRows(l, n, m),
    count: int(n),
    cp: int,
    code: ScriptCode
):<1> ScriptSet = let
    val index = script_extensions_index{n,m}(rows, count, cp)
in
    if index < 0 then
        @{kind = ScriptSingleton(), script = code, offset = 0, count = 1}
    else let
        val row = ext_row{n,m}(rows, index)
    in
        @{kind = ScriptExplicitSet(), script = code, offset = row.start, count = row.size}
    end
end

implement script_extensions_index{n,m}(rows, count, cp) = search{n,m}(rows, count, cp)

implement script_set(extensions, scripts, cp) = let
    val+ ScriptExtensions{n,m}(rows, tags, count, total) = extensions
in
    set_of{n,m}(rows, count, cp, @{code = property_value(scripts, cp)})
end

(* The set is a caller's record: its span is compared with the m tags once, then the member
   index with the span, so the tag read is at a proven index. *)
fn explicit_at{m:nat | m <= SCRIPT_EXTENSIONS_TAGS_MAX}{o,s,a:int}{l:addr}(
    tags: !ScriptTags(l, m),
    total: int(m),
    offset: int(o),
    size: int(s),
    at: int(a)
):<> ScriptCode =
    if offset < 0 then
        @{code = 0}
    else if size > total - offset then
        @{code = 0}
    else if at < 0 then
        @{code = 0}
    else if at >= size then
        @{code = 0}
    else
        @{code = ext_tag(tags, offset + at)}

implement script_set_at(extensions, set, index) = let
    val+ ScriptExtensions(rows, tags, count, total) = extensions
in
    if index < 0 then
        @{code = 0}
    else if index >= set.count then
        @{code = 0}
    else
        case+ set.kind of
        | ScriptSingleton() => set.script
        | ScriptExplicitSet() => explicit_at(tags, total, set.offset, set.count, index)
end

(* Tags at..at+left-1 of the table: one of them is code. *)
fun span_contains{m,o,s:nat | o + s <= m; m <= SCRIPT_EXTENSIONS_TAGS_MAX}{l:addr} .<s>. (
    left: int(s),
    tags: !ScriptTags(l, m),
    at: int(o),
    code: int
):<> bool =
    if left = 0 then
        false
    else let
        val found = ext_tag(tags, at) = code
    in
        found orelse span_contains(left - 1, tags, at + 1, code)
    end

(* Members 0..size-1 of an explicit set: a span outside the m tags reads code 0 for every
   member (as script_set_at does), so the span is compared with the table once. A singleton's
   members are all its script (script_set_contains below). *)
fn explicit_contains{m:nat | m <= SCRIPT_EXTENSIONS_TAGS_MAX}{o:int}{s:pos}{l:addr}(
    tags: !ScriptTags(l, m),
    total: int(m),
    offset: int(o),
    size: int(s),
    code: int
):<> bool =
    if offset < 0 then
        code = 0
    else if size > total - offset then
        code = 0
    else
        span_contains(size, tags, offset, code)

implement script_set_contains(extensions, set, code) = let
    val+ ScriptExtensions(rows, tags, count, total) = extensions
    val size = set.count
in
    if size <= 0 then
        false
    else
        case+ set.kind of
        | ScriptSingleton() => set.script.code = code.code
        | ScriptExplicitSet() => explicit_contains(tags, total, set.offset, size, code.code)
end
