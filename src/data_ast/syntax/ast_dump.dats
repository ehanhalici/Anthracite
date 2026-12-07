#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast_dump.sats"

implement kind_name(k) =
    case+ k of
    | KNone() => "None"
    | KPara() => "Para"
    | KH1() => "H1"
    | KH2() => "H2"
    | KH3() => "H3"
    | KH4() => "H4"
    | KH5() => "H5"
    | KH6() => "H6"
    | KUl() => "Ul"
    | KOl() => "Ol"
    | KLi() => "Li"
    | KQuote() => "Quote"
    | KCode() => "Code"
    | KHr() => "Hr"
    | KTable() => "Table"
    | KText() => "Text"
    | KWiki() => "Wiki"
    | KEmbed() => "Embed"
    | KTag() => "Tag"
    | KTask() => "Task"
    | KFn() => "Fn"
    | KFndef() => "Fndef"
    | KHigh() => "High"
    | KMath() => "Math"
    | KMathb() => "Mathb"
    | KFm() => "Fm"
    | KImage() => "Image"
    | KTd() => "Td"
    | KBold() => "Bold"
    | KItalic() => "Italic"
    | KStrike() => "Strike"
    | KLink() => "Link"
    | KMark() => "Mark"
    | KRaw() => "Raw"
    | KInfo() => "Info"
    | KEscape() => "Escape"
    | KCodeSpan() => "CodeSpan"
    | KUrl() => "Url"
    | KHtmlBlock() => "HtmlBlock"
    | KHtmlInline() => "HtmlInline"
    | KBreak() => "Break"
    | KComment() => "Comment"
    | KBlockId() => "BlockId"
    | KCallout() => "Callout"
    | KCalloutHead() => "CalloutHead"
    | KTableRow() => "Row"
    | KTableCell() => "Cell"
    | KTableDelim() => "Delim"
    | KLinkDest() => "LinkDest"
    | KLinkTitle() => "LinkTitle"
    | KWikiTarget() => "WikiTarget"
    | KWikiHeading() => "WikiHeading"
    | KWikiBlock() => "WikiBlock"
    | KWikiAlias() => "WikiAlias"
    | KFnInline() => "FnInline"
    | KMathBlock() => "MathBlock"
    | KDirective() => "Directive"

implement kind_is_leaf(k) =
    case+ k of
    | KText() => true
    | KMark() => true
    | KRaw() => true
    | KInfo() => true
    | KEscape() => true
    | KTag() => true
    | KTask() => true
    | KFn() => true
    | KUrl() => true
    | KBreak() => true
    | KBlockId() => true
    | KTableDelim() => true
    | KLinkDest() => true
    | KLinkTitle() => true
    | KWikiTarget() => true
    | KWikiHeading() => true
    | KWikiBlock() => true
    | KWikiAlias() => true
    | KHr() => true
    | KHtmlBlock() => true
    | KDirective() => true
    | KNone() => true
    | KTd() => true
    | KPara() => false
    | KH1() => false
    | KH2() => false
    | KH3() => false
    | KH4() => false
    | KH5() => false
    | KH6() => false
    | KUl() => false
    | KOl() => false
    | KLi() => false
    | KQuote() => false
    | KCode() => false
    | KTable() => false
    | KWiki() => false
    | KEmbed() => false
    | KFndef() => false
    | KHigh() => false
    | KMath() => false
    | KMathb() => false
    | KFm() => false
    | KImage() => false
    | KBold() => false
    | KItalic() => false
    | KStrike() => false
    | KLink() => false
    | KCodeSpan() => false
    | KComment() => false
    | KCallout() => false
    | KCalloutHead() => false
    | KTableRow() => false
    | KTableCell() => false
    | KFnInline() => false
    | KMathBlock() => false
    | KHtmlInline() => false

implement kind_is_container(k) = not(kind_is_leaf(k))

implement kind_is_block(k) =
    case+ k of
    | KPara() => true
    | KH1() => true
    | KH2() => true
    | KH3() => true
    | KH4() => true
    | KH5() => true
    | KH6() => true
    | KUl() => true
    | KOl() => true
    | KLi() => true
    | KQuote() => true
    | KCode() => true
    | KHr() => true
    | KTable() => true
    | KFndef() => true
    | KFm() => true
    | KHtmlBlock() => true
    | KCallout() => true
    | KCalloutHead() => true
    | KTableRow() => true
    | KTableCell() => true
    | KTableDelim() => true
    | KMathBlock() => true
    | KDirective() => true
    | KNone() => false
    | KText() => false
    | KWiki() => false
    | KEmbed() => false
    | KTag() => false
    | KTask() => false
    | KFn() => false
    | KHigh() => false
    | KMath() => false
    | KMathb() => false
    | KImage() => false
    | KTd() => false
    | KBold() => false
    | KItalic() => false
    | KStrike() => false
    | KLink() => false
    | KMark() => false
    | KRaw() => false
    | KInfo() => false
    | KEscape() => false
    | KCodeSpan() => false
    | KUrl() => false
    | KHtmlInline() => false
    | KBreak() => false
    | KComment() => false
    | KBlockId() => false
    | KLinkDest() => false
    | KLinkTitle() => false
    | KWikiTarget() => false
    | KWikiHeading() => false
    | KWikiBlock() => false
    | KWikiAlias() => false
    | KFnInline() => false

fun dump_char(dst: &Buf >> _, c: int): void = buf_push(dst, c)

(* The last rem bytes of s, n its length. *)
fun dump_str_m{n:nat}{rem:nat | rem <= n} .<rem>. (
    dst: &Buf >> _,
    s: string(n),
    n: int(n),
    rem: int(rem)
): void =
    if rem > 0 then let
        val () = dump_char(dst, c_str_byte(s, n - rem))
    in
        dump_str_m(dst, s, n, rem - 1)
    end else
        ()

fun dump_str{n:nat}(dst: &Buf >> _, s: string(n)): void = let
    val n = sz2i(string1_length(s))
in
    dump_str_m(dst, s, n, n)
end

(* Largest power of ten whose leading digit of v is nonzero (k bounds the steps). The sums and
   quotients are exact in 64 bits: v is a positive int and place stays at most 10^9. *)
fun dump_place{k:nat} .<k>. (k: int(k), v: llint, place: llint): llint =
    if k = 0 then
        place
    else if v / place >= 10LL then
        dump_place(k - 1, v, place * 10LL)
    else
        place

(* The byte of the character of a decimal digit d (0..9; llint has no narrowing to int). *)
fun digit_byte(d: llint): int =
    if d < 5LL then (
        if d < 2LL then
            (if d < 1LL then 48 else 49)
        else if d < 3LL then
            50
        else if d < 4LL then
            51
        else
            52
    ) else if d < 7LL then
        (if d < 6LL then 53 else 54)
    else if d < 8LL then
        55
    else if d < 9LL then
        56
    else
        57

(* The digit of v at the power of ten place. *)
fun dump_digit_byte(v: llint, place: llint): int = digit_byte((v / place) % 10LL)

fun dump_places{k:nat} .<k>. (k: int(k), dst: &Buf >> _, v: llint, place: llint): void =
    if k = 0 then
        ()
    else if place <= 0LL then
        ()
    else let
        val () = dump_char(dst, dump_digit_byte(v, place))
    in
        dump_places(k - 1, dst, v, place / 10LL)
    end

(* Most significant digit first; v is positive. *)
fun dump_digits(dst: &Buf >> _, v: llint): void = dump_places(11, dst, v, dump_place(10, v, 1LL))

fun dump_int(dst: &Buf >> _, v: int): void = let
    val m = g0int2int_int_llint(v)
in
    if m > 0LL then
        dump_digits(dst, m)
    else if m = 0LL then
        dump_char(dst, 48)
    else let
        val () = dump_char(dst, 126) (* ~ *)
    in
        (* 0 - m is positive for every negative m except the most negative int. *)
        if m > ~2147483648LL then
            dump_digits(dst, 0LL - m)
        else
            println!("event=ast_dump status=rejected reason=int_not_negatable")
    end
end

fun dump_label{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), dst: &Buf >> _): void = let
    val () = dump_str(dst, kind_name(doc_node_kind_at(d, i)))
    val () = dump_char(dst, 91)
    val () = dump_int(dst, doc_node_start_at(d, i))
    val () = dump_char(dst, 44)
    val () = dump_int(dst, doc_node_end_at(d, i))
in
    dump_char(dst, 93)
end

(* Pre-order over the subtree of root without a stack, through the parent links:
   going down to a first child writes "(", across to a sibling " ", back up ")".
   dump_down: i is still to be written; dump_up: its subtree is done. A link read
   from a node is parsed with node_ix before it is followed.
   left bounds the steps still allowed: a pre-order walk of a tree of n nodes
   takes at most two steps per node (down to it, back up from it), so
   2n + 2 steps cover every subtree of the document. *)
fun dump_down{n,t:nat}{k:nat}{i,r:nat | i < n; r < n} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    n: int(n),
    root: int(r),
    i: int(i),
    dst: &Buf >> _
): void =
    if left = 0 then
        ()
    else let
        val () = dump_label(d, i, dst)
        val fc = doc_node_first_child_at(d, i)
    in
        case+ node_ix(n, fc) of
        | @{found = true, at = f} => let
                val () = dump_char(dst, 40)
            in
                dump_down(left - 1, d, n, root, f, dst)
            end
        | @{found = false, at = _} => dump_up(left - 1, d, n, root, i, dst)
    end

and dump_up{n,t:nat}{k:nat}{i,r:nat | i < n; r < n} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    n: int(n),
    root: int(r),
    i: int(i),
    dst: &Buf >> _
): void =
    if left = 0 then
        ()
    else if i = root then
        ()
    else let
        val s = doc_node_next_sib_at(d, i)
    in
        case+ node_ix(n, s) of
        | @{found = true, at = si} => let
                val () = dump_char(dst, 32)
            in
                dump_down(left - 1, d, n, root, si, dst)
            end
        | @{found = false, at = _} => let
                val p = doc_node_parent_at(d, i)
                val () = dump_char(dst, 41)
            in
                case+ node_ix(n, p) of
                | @{found = true, at = pi} => dump_up(left - 1, d, n, root, pi, dst)
                | @{found = false, at = _} => ()
            end
    end

fun dump_node{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    dst: &Buf >> _
): void = let
    prval () = doc_bounds(d)
in
    dump_down(2 * n + 2, d, n, i, i, dst)
end

(* Each step visits one node; the roots after the first are set off by a space. *)
fun dump_roots_rest{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    dst: &Buf >> _
): void = let
    prval () = doc_bounds(d)
in
    if i >= n then
        ()
    else if doc_node_parent_at(d, i) < 0 then let
        val () = dump_char(dst, 32)
        val () = dump_node(d, n, i, dst)
    in
        dump_roots_rest(d, n, i + 1, dst)
    end else
        dump_roots_rest(d, n, i + 1, dst)
end

(* Each step visits one node; the first root is written without a space. *)
fun dump_roots_first{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    dst: &Buf >> _
): void = let
    prval () = doc_bounds(d)
in
    if i >= n then
        ()
    else if doc_node_parent_at(d, i) < 0 then let
        val () = dump_node(d, n, i, dst)
    in
        dump_roots_rest(d, n, i + 1, dst)
    end else
        dump_roots_first(d, n, i + 1, dst)
end

implement ast_dump(d, dst) = dump_roots_first(d, doc_node_count(d), 0, dst)
