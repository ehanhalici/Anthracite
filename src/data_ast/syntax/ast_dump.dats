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
#include "foundation/quotient.hats"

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

fn dump_char(dst: &Buf >> _, c: int):<1> void = buf_push(dst, c)

(* The last rem bytes of s, n its length. *)
fun dump_str_m{n:nat}{rem:nat | rem <= n} .<rem>. (
    dst: &Buf >> _,
    s: string(n),
    n: int(n),
    rem: int(rem)
):<1> void =
    if rem > 0 then let
        val () = dump_char(dst, c_str_byte(s, n - rem))
    in
        dump_str_m(dst, s, n, rem - 1)
    end else
        ()

fn dump_str{n:nat}(dst: &Buf >> _, s: string(n)):<1> void = let
    val n = sz2i(string1_length(s))
in
    dump_str_m(dst, s, n, n)
end

(* The quotient of p >= 1 by ten is below p: ten times p exceeds it. *)
prfn tenth_below{p:pos}(): [ndiv(p,10) < p] void = quotient_lt{p}{10}{p,10 * p}(mul_make{p,10}())

(* The largest of the places p, p / 10, ..., 1 at which v has a nonzero digit (1 when none). *)
fun dump_lead{v:nat}{p:pos} .<p>. (v: llint(v), place: llint(p)):<> [q:pos] llint(q) =
    if place = 1LL then
        place
    else if llint_ndiv(v, place) > 0LL then
        place
    else let
        prval () = tenth_below{p}()
        val next = llint_ndiv(place, 10LL)
    in
        if next > 0LL then dump_lead(v, next) else place
    end

(* The digits of v at the places p, p / 10, ..., 1, most significant first. *)
fun dump_places{v,p:nat} .<p>. (dst: &Buf >> _, v: llint(v), place: llint(p)):<1> void =
    if place = 0LL then
        ()
    else let
        prval () = tenth_below{p}()
        prval () = quotient_le{v,p}()
        val digit = int_of_llint(llint_nmod(llint_ndiv(v, place), 10LL))
        val () = dump_char(dst, 48 + digit)
    in
        dump_places(dst, v, llint_ndiv(place, 10LL))
    end

(* Most significant digit first; v is positive and below 10^10. *)
fn dump_digits{v:pos}(dst: &Buf >> _, v: llint(v)):<1> void =
    dump_places(dst, v, dump_lead(v, 1000000000LL))

fn dump_int(dst: &Buf >> _, v: int):<1> void = let
    val m = llint_of_any_int(v)
in
    if m > 0LL then
        dump_digits(dst, m)
    else if m = 0LL then
        dump_char(dst, 48)
    else let
        val () = dump_char(dst, 126) (* ~ *)
    in
        (* 0 - m is positive for every negative m except the most negative int. *)
        if m > llint_sub(0LL, 2147483648LL) then
            dump_digits(dst, llint_sub(0LL, m))
        else
            println!("event=ast_dump status=rejected reason=int_not_negatable")
    end
end

fn dump_label{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), dst: &Buf >> _):<1> void = let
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
):<1> void =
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
):<1> void =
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

fn dump_node{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    dst: &Buf >> _
):<1> void = let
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
):<1> void = let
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
):<1> void = let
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
