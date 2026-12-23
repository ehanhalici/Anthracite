#include "data_font/native/text/native_text_items_internal.hats"
#include "./../../../support/test_compare.hats"
#include "font/native/text/native_probe.hats"
#include "support/test_errors.hats"
staload "foundation/arith.sats"
staload "font/native/text/native_text_item_cases.sats"
#include "./../../../support/test_scalar_text.hats"
#include "./../../../support/test_fill.hats"

datatype ItemCase =
      ItemEmpty
    | ItemMixed
    | ItemCrLf
    | ItemNormalized
    | ItemGeneral
    | ItemStress

fun copy{c,n,i:nat} .<n>. (left: int(n), text: string, b: !BufN(c), index: int(i)): void =
    if left = 0 then
        ()
    else if index < bufn_capacity(b) then let
        val () = bufn_set(b, index, cstr_byte(text, index))
    in
        copy(left - 1, text, b, index + 1)
    end else
        ()

fun bytes(text: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(text) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(n, 1))
in
    let
        val () = copy(n, text, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, n)
    in
        b
    end
end

(* The grapheme flag at a run-time index: @(false, false) outside 0..n. *)
fun grapheme_opt{n:nat}(a: !NativeTextAnalysisOf(n), index: int): @(bool, bool) = let
    val k = airlock_int(index)
in
    if k < 0 then
        @(false, false)
    else if k > native_text_analysis_count(a) then
        @(false, false)
    else
        @(true, native_text_analysis_grapheme_at(a, k))
end

(* The item of a run-time row: None outside the rows. *)
fun items_get{n:nat}(items: !NativeTextItemsOf(n), row: int): Option_vt(NativeTextItem) = let
    val k = airlock_int(row)
in
    if k < 0 then
        None_vt()
    else if k < native_text_items_count(items) then
        Some_vt(native_text_items_at(items, k))
    else
        None_vt()
end

fun boundary{n:nat}(a: !NativeTextAnalysisOf(n), index: int): bool =
    if ieq(index, native_text_analysis_count(a)) then
        true
    else let
        val @(found, flag) = grapheme_opt(a, index)
    in
        found andalso flag
    end

fun member{n:nat}{i:int}(
    a: !NativeTextAnalysisOf(n),
    item: NativeTextItem,
    index: int(i)
): bool = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val script = probe_analysis_script(a, index)
    val @(known, flag) = grapheme_opt(a, index)
    val key =
        not(flag)
            orelse (ieq(script.code, item.script.code)
                andalso ieq(probe_analysis_level(a, index), item.level))
    val first = scalar_start_read(text, index)
    val last = scalar_end_read(text, index)
in
    known
        andalso key
        andalso first >= 0
        andalso last >= 0
        andalso ige(first, item.sourceStart)
        andalso ile(last, item.sourceEnd)
end

fun members{c,n:nat}{i:int} .<n>. (
    left: int(n),
    a: !NativeTextAnalysisOf(c),
    item: NativeTextItem,
    index: int(i)
): bool =
    if left = 0 then
        true
    else
        member(a, item, index) andalso members(left - 1, a, item, (index + 1))

fun covered_item{n:nat}(a: !NativeTextAnalysisOf(n), item: NativeTextItem, start: int): bool = let
    val script = probe_analysis_script(a, item.start)
in
    ieq(item.start, start)
        andalso igt(item.finish, start)
        andalso boundary(a, item.start)
        andalso boundary(a, item.finish)
        andalso ieq(item.level, probe_analysis_level(a, item.start))
        andalso ieq(item.script.code, script.code)
        andalso ilt(item.sourceStart, item.sourceEnd)
        andalso members(item.finish - item.start, a, item, item.start)
end

fun coverage{c,n,fuel:nat} .<fuel>. (
    fuel: int(fuel),
    a: !NativeTextAnalysisOf(c),
    items: !NativeTextItemsOf(n),
    row: int,
    start: int
): bool =
    if fuel = 0 then
        false
    else
        case+ items_get(items, row) of
        | ~None_vt() => ieq(start, native_text_analysis_count(a))
        | ~Some_vt(item) =>
            covered_item(a, item, start)
                andalso coverage(fuel - 1, a, items, (row + 1), item.finish)

fun coverage_checked{c,n:nat}(
    count: int,
    a: !NativeTextAnalysisOf(c),
    items: !NativeTextItemsOf(n)
): bool = let
    val fuel = airlock_int((count + 1))
in
    if fuel >= 0 then
        coverage(fuel, a, items, 0, 0)
    else
        false
end

fun starts{n,fuel:nat} .<fuel>. (
    fuel: int(fuel),
    items: !NativeTextItemsOf(n),
    row: int,
    index: int
): bool =
    if fuel = 0 then
        false
    else
        case+ items_get(items, row) of
        | ~None_vt() => false
        | ~Some_vt(item) => ieq(item.start, index) orelse starts(fuel - 1, items, (row + 1), index)

fun rtl(item: NativeTextItem): bool =
    case+ native_text_item_direction(item) of
    | ShapeRTL() => true
    | ShapeLTR() => false

fun mixed_items{n:nat}(items: !NativeTextItemsOf(n)): bool = let
    val count = native_text_items_count(items)
in
    if count = 2 then let
        val first = native_text_items_at(items, 0)
        val last = native_text_items_at(items, 1)
    in
        ieq(first.finish, 7)
            andalso ieq(last.start, 7)
            andalso ieq(last.finish, 10)
            andalso rtl(last)
            andalso ieq(last.sourceEnd, 15)
    end else
        false
end

fun normalized_items{n:nat}(items: !NativeTextItemsOf(n)): bool = let
    val count = native_text_items_count(items)
in
    if count = 1 then let
        val item = native_text_items_at(items, 0)
    in
        ieq(item.sourceEnd, 7)
    end else
        false
end

fun expectation{n:nat}(items: !NativeTextItemsOf(n), kind: ItemCase): bool =
    case+ kind of
    | ItemEmpty() => ieq(native_text_items_count(items), 0)
    | ItemMixed() => mixed_items(items)
    | ItemCrLf() => let
            val fuel = airlock_int((native_text_items_count(items) + 1))
        in
            if fuel >= 0 then
                not(starts(fuel, items, 0, 2)) andalso starts(fuel, items, 0, 3)
            else
                false
        end
    | ItemNormalized() => normalized_items(items)
    | ItemGeneral() => ige(native_text_items_count(items), 1)
    | ItemStress() => ieq(native_text_items_count(items), WORD16_MODULUS)

fun items_checked{n:nat}(
    a: !NativeTextAnalysis,
    items: NativeTextItemsOf(n),
    kind: ItemCase
): Nat = let
    val ok =
        coverage_checked(native_text_items_count(items), a, items) andalso expectation(items, kind)
    val () = native_text_items_dispose(items)
in
    test_miss(ok)
end

(* The gate of a plain start (no caller in src: every walk starts at 0 and advances): a start below 0 does not
   advance (logged as rejected); at or past the end the finish is the end. *)
fn native_text_item_finish{n:nat}{s:int}(
    a: !NativeTextAnalysisOf(n),
    start: int(s)
): [r:int | r >= ~1; r <= n] int(r) = let
    val limit = native_text_analysis_count(a)
in
    if start < 0 then let
        val () = println!("event=native_text_item_finish status=rejected reason=negative_start")
    in
        ~1
    end else if start >= limit then
        limit
    else
        native_text_item_finish_at(a, start)
end

(* A negative start is rejected as ~1 (logged), never mapped to a boundary. *)
fun rejected_start(a: !NativeTextAnalysis): Nat = test_miss(ieq(native_text_item_finish(a, ~3), ~1))

fun analyzed(a: NativeTextAnalysis, kind: ItemCase): Nat = let
    val rejection = rejected_start(a)
    val built = (
        case+ native_text_items_make(a) of
        | ~NativeItemsRejected(e) => 1
        | ~NativeItemsAccepted(items) => items_checked(a, items, kind)
    ): Nat
    val errors: Nat = rejection + built
    val () = native_text_analysis_dispose(a)
in
    errors
end

fun check(assets: !NativeTextAssets, text: string, kind: ItemCase): Nat = let
    val source = bytes(text)
    val errors = (
        case+ native_text_analyze(assets, source, buf_len(source), AutoLtr()) of
        | ~NativeAnalysisRejected(e) => 1
        | ~NativeAnalysisAccepted(a) => analyzed(a, kind)
    ): Nat
    val () = buf_free(source)
in
    errors
end

fun repeated{c,n,i:nat | 3 * (n + i) <= c} .<n>. (
    left: int(n),
    source: !BufN(c),
    index: int(i)
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(source, 3 * index, 97)
        and () = bufn_set(source, 3 * index + 1, 216)
        val () = bufn_set(source, 3 * index + 2, 168)
    in
        repeated(left - 1, source, index + 1)
    end

fun stress(assets: !NativeTextAssets): Nat = let
    val sn = bufn_make(98304)
    val () = repeated(WORD16_SIGN_BIT, sn, 0)
    val source = buf_index_close(sn)
    val () = test_fill(source)
    val errors = (
        case+ native_text_analyze(assets, source, buf_len(source), AutoLtr()) of
        | ~NativeAnalysisRejected(e) => 1
        | ~NativeAnalysisAccepted(a) => analyzed(a, ItemStress())
    ): Nat
    val () = buf_free(source)
in
    errors
end

implement native_text_item_cases(assets) =
    check(assets, "", ItemEmpty())
        + check(assets, "Türkçe بَب", ItemMixed())
        + check(assets, "a\r\nb", ItemCrLf())
        + check(assets, "Ş İ", ItemNormalized())
        + check(assets, "aَب", ItemGeneral())
        + check(assets, "a ⁧ب1ب⁩z", ItemGeneral())
        + check(assets, "a 👩‍👩‍👧 b", ItemGeneral())
        + check(assets, "à̕ ب", ItemGeneral())
        + stress(assets)
