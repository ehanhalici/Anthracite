#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_info.sats"

fun missing(): GsubLigatureResult = @{matched = false, glyph = 0, components = 0, rule = 0}

fun rule_bad(): GsubLigatureMatchStatus = let
    val () = println!("event=ligature_match status=rejected reason=rule_outside_set")
in
    LigatureMiss()
end

(* Reads input[s+i], i < n, inside the c bytes: 4*(s+i+n) <= c; the rule holds its components
   (4 + 2*(i+n) <= length), so each is a proven read. *)
fun components{nb,o,l,n,i,s,c:nat | o + l <= nb; 4 + 2 * (i + n) <= l; 4 * (s + i + n) <= c} .<n>. (
    n: int(n),
    b: !BufN(nb),
    sp: OtSpanAt(o, l),
    input: !BufN(c),
    start: int(s),
    i: int(i),
    remaining: &int >> _
): GsubLigatureMatchStatus =
    if n = 0 then
        LigatureHit()
    else if ile(remaining, 0) then
        LigatureBudget()
    else let
        val () = remaining := isub(remaining, 1)
    in
        if ine(ot_u16n(b, sp, 4 + 2 * i), bufn_get32(input, start + i)) then
            LigatureMiss()
        else
            components(n - 1, b, sp, input, start, i + 1, remaining)
    end

(* The rule's size is a uint16 read: it is checked against the column (s + size <= k, size >= 1) and the rule. *)
fun checked{nb,o,l,c,k,s,z:nat | o + l <= nb; s < k; 4 * k <= c}(
    b: !BufN(nb),
    sp: OtSpanAt(o, l),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    size: int(z),
    remaining: &int >> _
): GsubLigatureMatchStatus =
    if size < 1 then
        LigatureMiss()
    else if size > count - start then
        LigatureMiss()
    else if 4 + 2 * (size - 1) > sp.length then
        rule_bad()
    else
        components(size - 1, b, sp, input, start + 1, 0, remaining)

(* The result of one rule: Hit with the glyph read at 0 once the rule holds its header. *)
fun rule_hit{nb,o,l:nat | o + l <= nb}(
    b: !BufN(nb),
    rule: OtSpanAt(o, l),
    size: int,
    index: int
): GsubLigatureResult =
    if rule.length < 4 then
        missing()
    else
        @{matched = true, glyph = ot_u16n(b, rule, 0), components = size, rule = index}

fun rule_try{nb,o,l,c,k,s:nat | o + l <= nb; s < k; 4 * k <= c}(
    b: !BufN(nb),
    rule: OtSpanAt(o, l),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    index: int,
    remaining: &int >> _
): GsubLigatureMatch =
    if rule.length < 4 then
        @{status = rule_bad(), result = missing()}
    else let
        val size = ot_u16n(b, rule, 2)
    in
        case+ checked(b, rule, input, count, start, size, remaining) of
        | LigatureHit() => @{status = LigatureHit(), result = rule_hit(b, rule, size, index)}
        | LigatureBudget() => @{status = LigatureBudget(), result = missing()}
        | LigatureMiss() => @{status = LigatureMiss(), result = missing()}
    end

fun rule_in{nb,c,k,s:nat | s < k; 4 * k <= c}(
    b: !BufN(nb),
    child: OtChild,
    input: !BufN(c),
    count: int(k),
    start: int(s),
    index: int,
    remaining: &int >> _
): GsubLigatureMatch = let
    val rs = ot_span_lift(child.span)
in
    if ot_span_in(bufn_len(b), rs) then
        rule_try(b, rs, input, count, start, index, remaining)
    else
        @{status = rule_bad(), result = missing()}
end

fun rules{nb,n:nat}{c,k,s:nat | s < k; 4 * k <= c} .<n>. (
    n: int(n),
    b: !BufN(nb),
    set: OtSpan,
    input: !BufN(c),
    count: int(k),
    start: int(s),
    index: int,
    remaining: &int >> _
): GsubLigatureMatch =
    if n = 0 then
        @{status = LigatureMiss(), result = missing()}
    else if ile(remaining, 0) then
        @{status = LigatureBudget(), result = missing()}
    else let
        val () = remaining := isub(remaining, 1)
        val child = gsub_ligature_rule_in(b, set, index)
        val r = (
            case+ child.kind of
            | ChildPresent() => rule_in(b, child, input, count, start, index, remaining)
            | ChildMissing() => @{status = rule_bad(), result = missing()}
            | ChildInvalid() => @{status = rule_bad(), result = missing()}
        ): GsubLigatureMatch
    in
        case+ r.status of
        | LigatureHit() => r
        | LigatureBudget() => r
        | LigatureMiss() => rules(n - 1, b, set, input, count, start, iadd(index, 1), remaining)
    end

fun looked{nb,c,k,s,m:nat | s < k; 4 * k <= c; m <= nb}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    remaining: &int >> _
): GsubLigatureMatch = let
    val index = ot_coverage_index_bound{nb,m}(b, info.coverage, bufn_get32(input, start))
in
    if not(index.found) then
        @{status = LigatureMiss(), result = missing()}
    else let
        val child = gsub_ligature_set_in(b, info, index.index)
        val n = gsub_ligature_set_count_in(b, child)
    in
        rules(n, b, child.span, input, count, start, 0, remaining)
    end
end

(* count and start are parsed once against the column: a window that does not fit it is a miss. *)
implement gsub_ligature_info_query_in{nb,c,m}(b, info, input, count, start, remaining) = let
    val k = airlock_int(count)
    and s = airlock_int(start)
in
    if k < 0 then
        @{status = LigatureMiss(), result = missing()}
    else if s < 0 then
        @{status = LigatureMiss(), result = missing()}
    else if s >= k then
        @{status = LigatureMiss(), result = missing()}
    else if 4 * k <= bufn_capacity(input) then
        looked(b, info, input, k, s, remaining)
    else
        @{status = LigatureMiss(), result = missing()}
end

fun image_log(): GsubLigatureMatch = let
    val () = println!("event=ligature_match status=rejected reason=image_shorter_than_table")
in
    @{status = LigatureMiss(), result = missing()}
end

fun queried{nb,c,m:nat}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &int >> _
): GsubLigatureMatch =
    if info.image <= bufn_capacity(b) then
        gsub_ligature_info_query_in{nb,c,m}(b, info, input, count, start, remaining)
    else
        image_log()

implement gsub_ligatures_query(b, table, input, count, start, remaining) = let
    val+ GsubLigatures(info) = table
    val () = buf_index_borrow(b)
    val r = queried(b, info, input, count, start, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end

implement gsub_ligatures_match(b, table, input, count, start) = let
    var remaining: int = OT_LIGATURE_MATCH_BUDGET
    val query = gsub_ligatures_query(b, table, input, count, start, remaining)
in
    case+ query.status of
    | LigatureHit() => query.result
    | LigatureMiss() => query.result
    | LigatureBudget() => missing()
end

implement gsub_ligatures_dispose(table) = let
    val+ ~GsubLigatures(info) = table
in
    ()
end
