#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "data_ast/document/doc.sats"
#include "data_ast/node_kind_codes.hats"

implement kind_code(k) =
    case+ k of
    | KNone() => KIND_CODE_NONE
    | KPara() => KIND_CODE_PARA
    | KH1() => KIND_CODE_H1
    | KH2() => KIND_CODE_H2
    | KH3() => KIND_CODE_H3
    | KH4() => KIND_CODE_H4
    | KH5() => KIND_CODE_H5
    | KH6() => KIND_CODE_H6
    | KUl() => KIND_CODE_UL
    | KOl() => KIND_CODE_OL
    | KLi() => KIND_CODE_LI
    | KQuote() => KIND_CODE_QUOTE
    | KCode() => KIND_CODE_CODE
    | KHr() => KIND_CODE_HR
    | KTable() => KIND_CODE_TABLE
    | KText() => KIND_CODE_TEXT
    | KWiki() => KIND_CODE_WIKI
    | KEmbed() => KIND_CODE_EMBED
    | KTag() => KIND_CODE_TAG
    | KTask() => KIND_CODE_TASK
    | KFn() => KIND_CODE_FN
    | KFndef() => KIND_CODE_FNDEF
    | KHigh() => KIND_CODE_HIGH
    | KMath() => KIND_CODE_MATH
    | KMathb() => KIND_CODE_MATHB
    | KFm() => KIND_CODE_FM
    | KImage() => KIND_CODE_IMAGE
    | KTd() => KIND_CODE_TD
    | KBold() => KIND_CODE_BOLD
    | KItalic() => KIND_CODE_ITALIC
    | KStrike() => KIND_CODE_STRIKE
    | KLink() => KIND_CODE_LINK
    | KMark() => KIND_CODE_MARK
    | KRaw() => KIND_CODE_RAW
    | KInfo() => KIND_CODE_INFO
    | KEscape() => KIND_CODE_ESCAPE
    | KCodeSpan() => KIND_CODE_CODESPAN
    | KUrl() => KIND_CODE_URL
    | KHtmlBlock() => KIND_CODE_HTMLBLOCK
    | KHtmlInline() => KIND_CODE_HTMLINLINE
    | KBreak() => KIND_CODE_BREAK
    | KComment() => KIND_CODE_COMMENT
    | KBlockId() => KIND_CODE_BLOCKID
    | KCallout() => KIND_CODE_CALLOUT
    | KCalloutHead() => KIND_CODE_CALLOUTHEAD
    | KTableRow() => KIND_CODE_TABLEROW
    | KTableCell() => KIND_CODE_TABLECELL
    | KTableDelim() => KIND_CODE_TABLEDELIM
    | KLinkDest() => KIND_CODE_LINKDEST
    | KLinkTitle() => KIND_CODE_LINKTITLE
    | KWikiTarget() => KIND_CODE_WIKITARGET
    | KWikiHeading() => KIND_CODE_WIKIHEADING
    | KWikiBlock() => KIND_CODE_WIKIBLOCK
    | KWikiAlias() => KIND_CODE_WIKIALIAS
    | KFnInline() => KIND_CODE_FNINLINE
    | KMathBlock() => KIND_CODE_MATHBLOCK
    | KDirective() => KIND_CODE_DIRECTIVE

implement is_heading(k) = let
    val c = kind_code(k)
in
    c = KIND_CODE_H1
        orelse c = KIND_CODE_H2
        orelse c = KIND_CODE_H3
        orelse c = KIND_CODE_H4
        orelse c = KIND_CODE_H5
        orelse c = KIND_CODE_H6
end

implement has_own_height(k) = let
    val c = kind_code(k)
in
    c = KIND_CODE_IMAGE orelse c = KIND_CODE_EMBED orelse c = KIND_CODE_MATHB
end

implement is_inline(k) = let
    val c = kind_code(k)
in
    c = KIND_CODE_TEXT
        orelse c = KIND_CODE_WIKI
        orelse c = KIND_CODE_EMBED
        orelse c = KIND_CODE_TAG
        orelse c = KIND_CODE_FN
        orelse c = KIND_CODE_HIGH
        orelse c = KIND_CODE_MATH
        orelse c = KIND_CODE_MATHB
        orelse c = KIND_CODE_TD
        orelse c = KIND_CODE_BOLD
        orelse c = KIND_CODE_ITALIC
        orelse c = KIND_CODE_STRIKE
        orelse c = KIND_CODE_LINK
        orelse c = KIND_CODE_MARK
        orelse c = KIND_CODE_RAW
        orelse c = KIND_CODE_INFO
        orelse c = KIND_CODE_ESCAPE
        orelse c = KIND_CODE_CODESPAN
        orelse c = KIND_CODE_URL
        orelse c = KIND_CODE_HTMLINLINE
        orelse c = KIND_CODE_BREAK
        orelse c = KIND_CODE_COMMENT
        orelse c = KIND_CODE_BLOCKID
        orelse c = KIND_CODE_LINKDEST
        orelse c = KIND_CODE_LINKTITLE
        orelse c = KIND_CODE_WIKITARGET
        orelse c = KIND_CODE_WIKIHEADING
        orelse c = KIND_CODE_WIKIBLOCK
        orelse c = KIND_CODE_WIKIALIAS
        orelse c = KIND_CODE_FNINLINE
end
