#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast_dump.sats"

(* Every node kind predicate against a reference truth table.  The table below was generated
   from the per-kind `case` predicates that the kind-code comparisons replaced: for each
   constructor of NodeKind, the list of predicates (by index) that were true.
   `kind_expect` is an exhaustive `case+` over NodeKind, so a new constructor cannot be
   added without extending the table.  `kind_ctor_at` lists the constructors in code order
   (KDirective, code 90, last), `kind_table` checks the code of each and all predicates for each. *)

fun miss(ok: bool): [x:nat | x <= 1] int(x) = if ok then 0 else 1

fun kind_pred_at(k: NodeKind, i: int): bool =
    case+ i of
    | 0 => is_heading(k)
    | 1 => is_inline(k)
    | 2 => kind_is_leaf(k)
    | 3 => kind_is_block(k)
    | _ => false

fun kind_ctor_at(i: int): NodeKind =
    case+ i of
    | 0 => KNone()
    | 1 => KPara()
    | 2 => KH1()
    | 3 => KH2()
    | 4 => KH3()
    | 5 => KH4()
    | 6 => KH5()
    | 7 => KH6()
    | 8 => KUl()
    | 9 => KOl()
    | 10 => KLi()
    | 11 => KQuote()
    | 12 => KCode()
    | 13 => KHr()
    | 14 => KTable()
    | 15 => KText()
    | 16 => KWiki()
    | 17 => KEmbed()
    | 18 => KTag()
    | 19 => KTask()
    | 20 => KFn()
    | 21 => KFndef()
    | 22 => KHigh()
    | 23 => KMath()
    | 24 => KMathb()
    | 25 => KFm()
    | 26 => KImage()
    | 27 => KTd()
    | 28 => KBold()
    | 29 => KItalic()
    | 30 => KStrike()
    | 31 => KLink()
    | 32 => KMark()
    | 33 => KRaw()
    | 34 => KInfo()
    | 35 => KEscape()
    | 36 => KCodeSpan()
    | 37 => KUrl()
    | 38 => KHtmlBlock()
    | 39 => KHtmlInline()
    | 40 => KBreak()
    | 41 => KComment()
    | 42 => KBlockId()
    | 43 => KCallout()
    | 44 => KCalloutHead()
    | 45 => KTableRow()
    | 46 => KTableCell()
    | 47 => KTableDelim()
    | 48 => KLinkDest()
    | 49 => KLinkTitle()
    | 50 => KWikiTarget()
    | 51 => KWikiHeading()
    | 52 => KWikiBlock()
    | 53 => KWikiAlias()
    | 54 => KFnInline()
    | 55 => KMathBlock()
    | _ => KDirective()

fun kind_expect(k: NodeKind, i: int): bool =
    case+ k of
    | KNone() => i = 2
    | KPara() => i = 3
    | KH1() => i = 0 orelse i = 3
    | KH2() => i = 0 orelse i = 3
    | KH3() => i = 0 orelse i = 3
    | KH4() => i = 0 orelse i = 3
    | KH5() => i = 0 orelse i = 3
    | KH6() => i = 0 orelse i = 3
    | KUl() => i = 3
    | KOl() => i = 3
    | KLi() => i = 3
    | KQuote() => i = 3
    | KCode() => i = 3
    | KHr() => i = 2 orelse i = 3
    | KTable() => i = 3
    | KText() => i = 1 orelse i = 2
    | KWiki() => i = 1
    | KEmbed() => i = 1
    | KTag() => i = 1 orelse i = 2
    | KTask() => i = 2
    | KFn() => i = 1 orelse i = 2
    | KFndef() => i = 3
    | KHigh() => i = 1
    | KMath() => i = 1
    | KMathb() => i = 1
    | KFm() => i = 3
    | KImage() => false
    | KTd() => i = 1 orelse i = 2
    | KBold() => i = 1
    | KItalic() => i = 1
    | KStrike() => i = 1
    | KLink() => i = 1
    | KMark() => i = 1 orelse i = 2
    | KRaw() => i = 1 orelse i = 2
    | KInfo() => i = 1 orelse i = 2
    | KEscape() => i = 1 orelse i = 2
    | KCodeSpan() => i = 1
    | KUrl() => i = 1 orelse i = 2
    | KHtmlBlock() => i = 2 orelse i = 3
    | KHtmlInline() => i = 1
    | KBreak() => i = 1 orelse i = 2
    | KComment() => i = 1
    | KBlockId() => i = 1 orelse i = 2
    | KCallout() => i = 3
    | KCalloutHead() => i = 3
    | KTableRow() => i = 3
    | KTableCell() => i = 3
    | KTableDelim() => i = 2 orelse i = 3
    | KLinkDest() => i = 1 orelse i = 2
    | KLinkTitle() => i = 1 orelse i = 2
    | KWikiTarget() => i = 1 orelse i = 2
    | KWikiHeading() => i = 1 orelse i = 2
    | KWikiBlock() => i = 1 orelse i = 2
    | KWikiAlias() => i = 1 orelse i = 2
    | KFnInline() => i = 1
    | KMathBlock() => i = 3
    | KDirective() => i = 2 orelse i = 3

fun kind_row{p:nat}{a:nat} .<p>. (p: int(p), k: NodeKind, acc: int(a)): [n:nat] int(n) =
    if p = 0 then
        acc
    else let
        val i = p - 1
        val bad = miss(kind_pred_at(k, i) = kind_expect(k, i))
    in
        kind_row(p - 1, k, acc + bad)
    end

fun kind_want{i:int}(i: int(i)): [w:int] int(w) = if i < 56 then i else 90

fun kind_table{c:nat}{a:nat} .<c>. (c: int(c), acc: int(a)): [n:nat] int(n) =
    if c = 0 then
        acc
    else let
        val i = c - 1
        val k = kind_ctor_at(i)
        val bad = miss(kind_code(k) = kind_want(i))
    in
        kind_table(c - 1, kind_row(4, k, acc + bad))
    end

implement main0() = let
    val errors = kind_table(57, 0)
    val () = println!("event=node_kind_predicate_table errors=", errors)
in
    if errors > 0 then exit(1) else ()
end
