#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast_dump.sats"
#include "data_ast/node_kind_codes.hats"

implement kind_is_leaf(k) = let
    val c = kind_code(k)
in
    c = KIND_CODE_TEXT
        orelse c = KIND_CODE_MARK
        orelse c = KIND_CODE_RAW
        orelse c = KIND_CODE_INFO
        orelse c = KIND_CODE_ESCAPE
        orelse c = KIND_CODE_TAG
        orelse c = KIND_CODE_TASK
        orelse c = KIND_CODE_FN
        orelse c = KIND_CODE_URL
        orelse c = KIND_CODE_BREAK
        orelse c = KIND_CODE_BLOCKID
        orelse c = KIND_CODE_TABLEDELIM
        orelse c = KIND_CODE_LINKDEST
        orelse c = KIND_CODE_LINKTITLE
        orelse c = KIND_CODE_WIKITARGET
        orelse c = KIND_CODE_WIKIHEADING
        orelse c = KIND_CODE_WIKIBLOCK
        orelse c = KIND_CODE_WIKIALIAS
        orelse c = KIND_CODE_HR
        orelse c = KIND_CODE_HTMLBLOCK
        orelse c = KIND_CODE_DIRECTIVE
        orelse c = KIND_CODE_NONE
        orelse c = KIND_CODE_TD
end

implement kind_is_block(k) = let
    val c = kind_code(k)
in
    c = KIND_CODE_PARA
        orelse c = KIND_CODE_H1
        orelse c = KIND_CODE_H2
        orelse c = KIND_CODE_H3
        orelse c = KIND_CODE_H4
        orelse c = KIND_CODE_H5
        orelse c = KIND_CODE_H6
        orelse c = KIND_CODE_UL
        orelse c = KIND_CODE_OL
        orelse c = KIND_CODE_LI
        orelse c = KIND_CODE_QUOTE
        orelse c = KIND_CODE_CODE
        orelse c = KIND_CODE_HR
        orelse c = KIND_CODE_TABLE
        orelse c = KIND_CODE_FNDEF
        orelse c = KIND_CODE_FM
        orelse c = KIND_CODE_HTMLBLOCK
        orelse c = KIND_CODE_CALLOUT
        orelse c = KIND_CODE_CALLOUTHEAD
        orelse c = KIND_CODE_TABLEROW
        orelse c = KIND_CODE_TABLECELL
        orelse c = KIND_CODE_TABLEDELIM
        orelse c = KIND_CODE_MATHBLOCK
        orelse c = KIND_CODE_DIRECTIVE
end
