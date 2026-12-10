#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "ui_workspace/commands/ui_cmd.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

implement cmd_code(k) =
    case+ k of
    | CMD_NONE() => 0
    | CMD_CARET_LEFT() => 1
    | CMD_CARET_RIGHT() => 2
    | CMD_CARET_UP() => 3
    | CMD_CARET_DOWN() => 4
    | CMD_CARET_LINE_START() => 5
    | CMD_CARET_LINE_END() => 6
    | CMD_BACKSPACE() => 7
    | CMD_DELETE() => 8
    | CMD_SELECT_ALL() => 9
    | CMD_DELETE_SELECTION() => 10
    | CMD_COLLAPSE_SELECTION() => 11
    | CMD_COPY() => 12
    | CMD_PASTE() => 13
    | CMD_CUT() => 14
    | CMD_SAVE() => 15
    | CMD_UNDO() => 16
    | CMD_REDO() => 17
    | CMD_WRAP_BOLD() => 18
    | CMD_WRAP_ITALIC() => 19
    | CMD_WRAP_WIKILINK() => 20
    | CMD_SELECT_LEFT() => 21
    | CMD_SELECT_RIGHT() => 22
    | CMD_SELECT_UP() => 23
    | CMD_SELECT_DOWN() => 24
    | CMD_SELECT_LINE_START() => 25
    | CMD_SELECT_LINE_END() => 26
    | CMD_INDENT() => 28
    | CMD_NEWLINE() => 30
    | CMD_TEXT_INPUT() => 31
    | CMD_OPEN_SEARCH() => 35
    | CMD_CLOSE_TAB() => 36
    | CMD_NEW_TAB() => 37
    | CMD_NEW_FILE() => 38
    | CMD_NEW_FOLDER() => 39
    | CMD_TOGGLE_VIEW() => 40
    | CMD_ESCAPE() => 41
    | CMD_WORD_LEFT() => 43
    | CMD_WORD_RIGHT() => 44
    | CMD_SELECT_WORD_LEFT() => 45
    | CMD_SELECT_WORD_RIGHT() => 46
    | CMD_DELETE_WORD_LEFT() => 47
    | CMD_DELETE_WORD_RIGHT() => 48
    | CMD_DOC_START() => 49
    | CMD_DOC_END() => 50
    | CMD_SELECT_DOC_START() => 51
    | CMD_SELECT_DOC_END() => 52
    | CMD_PAGE_UP() => 53
    | CMD_PAGE_DOWN() => 54
    | CMD_SELECT_PAGE_UP() => 55
    | CMD_SELECT_PAGE_DOWN() => 56
    | CMD_NEXT_TAB() => 57
    | CMD_PREV_TAB() => 58
    | CMD_NAV_BACK() => 59
    | CMD_NAV_FORWARD() => 60
    | CMD_OPEN_DOC_SEARCH() => 61
    | CMD_KILL_LINE() => 62
    | CMD_RELOAD_KEYBINDINGS() => 63
    | CMD_DOC_FONT_INCREASE() => 64
    | CMD_DOC_FONT_DECREASE() => 65
    | CMD_SPLIT_TOGGLE() => 66
    | CMD_PARA_UP() => 67
    | CMD_PARA_DOWN() => 68
    | CMD_SELECT_PARA_UP() => 69
    | CMD_SELECT_PARA_DOWN() => 70

fun cmd_of_code_a(n: int): Cmd =
    if n = 1 then
        CMD_CARET_LEFT
    else if n = 2 then
        CMD_CARET_RIGHT
    else if n = 3 then
        CMD_CARET_UP
    else if n = 4 then
        CMD_CARET_DOWN
    else if n = 5 then
        CMD_CARET_LINE_START
    else if n = 6 then
        CMD_CARET_LINE_END
    else if n = 7 then
        CMD_BACKSPACE
    else if n = 8 then
        CMD_DELETE
    else if n = 9 then
        CMD_SELECT_ALL
    else if n = 10 then
        CMD_DELETE_SELECTION
    else if n = 11 then
        CMD_COLLAPSE_SELECTION
    else if n = 12 then
        CMD_COPY
    else if n = 13 then
        CMD_PASTE
    else if n = 14 then
        CMD_CUT
    else if n = 15 then
        CMD_SAVE
    else if n = 16 then
        CMD_UNDO
    else if n = 17 then
        CMD_REDO
    else if n = 18 then
        CMD_WRAP_BOLD
    else if n = 19 then
        CMD_WRAP_ITALIC
    else
        CMD_NONE

fun cmd_of_code_b(n: int): Cmd =
    if n = 20 then
        CMD_WRAP_WIKILINK
    else if n = 21 then
        CMD_SELECT_LEFT
    else if n = 22 then
        CMD_SELECT_RIGHT
    else if n = 23 then
        CMD_SELECT_UP
    else if n = 24 then
        CMD_SELECT_DOWN
    else if n = 25 then
        CMD_SELECT_LINE_START
    else if n = 26 then
        CMD_SELECT_LINE_END
    else if n = 28 then
        CMD_INDENT
    else if n = 30 then
        CMD_NEWLINE
    else if n = 31 then
        CMD_TEXT_INPUT
    else if n = 35 then
        CMD_OPEN_SEARCH
    else if n = 36 then
        CMD_CLOSE_TAB
    else if n = 37 then
        CMD_NEW_TAB
    else if n = 38 then
        CMD_NEW_FILE
    else if n = 39 then
        CMD_NEW_FOLDER
    else if n = 40 then
        CMD_TOGGLE_VIEW
    else if n = 41 then
        CMD_ESCAPE
    else
        CMD_NONE

fun cmd_of_code_c(n: int): Cmd =
    if n = 43 then
        CMD_WORD_LEFT
    else if n = 44 then
        CMD_WORD_RIGHT
    else if n = 45 then
        CMD_SELECT_WORD_LEFT
    else if n = 46 then
        CMD_SELECT_WORD_RIGHT
    else if n = 47 then
        CMD_DELETE_WORD_LEFT
    else if n = 48 then
        CMD_DELETE_WORD_RIGHT
    else if n = 49 then
        CMD_DOC_START
    else if n = 50 then
        CMD_DOC_END
    else if n = 51 then
        CMD_SELECT_DOC_START
    else if n = 52 then
        CMD_SELECT_DOC_END
    else if n = 53 then
        CMD_PAGE_UP
    else if n = 54 then
        CMD_PAGE_DOWN
    else if n = 55 then
        CMD_SELECT_PAGE_UP
    else if n = 56 then
        CMD_SELECT_PAGE_DOWN
    else if n = 57 then
        CMD_NEXT_TAB
    else if n = 58 then
        CMD_PREV_TAB
    else if n = 59 then
        CMD_NAV_BACK
    else if n = 60 then
        CMD_NAV_FORWARD
    else if n = 61 then
        CMD_OPEN_DOC_SEARCH
    else if n = 62 then
        CMD_KILL_LINE
    else if n = 63 then
        CMD_RELOAD_KEYBINDINGS
    else if n = 64 then
        CMD_DOC_FONT_INCREASE
    else if n = 65 then
        CMD_DOC_FONT_DECREASE
    else if n = 66 then
        CMD_SPLIT_TOGGLE
    else if n = 67 then
        CMD_PARA_UP
    else if n = 68 then
        CMD_PARA_DOWN
    else if n = 69 then
        CMD_SELECT_PARA_UP
    else if n = 70 then
        CMD_SELECT_PARA_DOWN
    else
        CMD_NONE

implement cmd_of_code(n) =
    if n < 20 then
        cmd_of_code_a(n)
    else if n < 42 then
        cmd_of_code_b(n)
    else
        cmd_of_code_c(n)

implement is_cmd(a, b) = cmd_code(a) = cmd_code(b)

(* Whether a command, run on a document (tabs_cmd), moves its caret or edits text at it: the
   view then follows the caret. Select all and collapse keep the view where it is; paste, text
   input and newline insert through tabs_ins (which follows on its own); cut deletes the
   selection like delete selection; the rest do not touch the document. *)
implement cmd_caret_effect(k) =
    case+ k of
    | CMD_NONE() => CaretStays()
    | CMD_CARET_LEFT() => CaretFollows()
    | CMD_CARET_RIGHT() => CaretFollows()
    | CMD_CARET_UP() => CaretFollows()
    | CMD_CARET_DOWN() => CaretFollows()
    | CMD_CARET_LINE_START() => CaretFollows()
    | CMD_CARET_LINE_END() => CaretFollows()
    | CMD_BACKSPACE() => CaretFollows()
    | CMD_DELETE() => CaretFollows()
    | CMD_SELECT_ALL() => CaretStays()
    | CMD_DELETE_SELECTION() => CaretFollows()
    | CMD_COLLAPSE_SELECTION() => CaretStays()
    | CMD_COPY() => CaretStays()
    | CMD_PASTE() => CaretStays()
    | CMD_CUT() => CaretFollows()
    | CMD_SAVE() => CaretStays()
    | CMD_UNDO() => CaretFollows()
    | CMD_REDO() => CaretFollows()
    | CMD_WRAP_BOLD() => CaretFollows()
    | CMD_WRAP_ITALIC() => CaretFollows()
    | CMD_WRAP_WIKILINK() => CaretFollows()
    | CMD_SELECT_LEFT() => CaretFollows()
    | CMD_SELECT_RIGHT() => CaretFollows()
    | CMD_SELECT_UP() => CaretFollows()
    | CMD_SELECT_DOWN() => CaretFollows()
    | CMD_SELECT_LINE_START() => CaretFollows()
    | CMD_SELECT_LINE_END() => CaretFollows()
    | CMD_INDENT() => CaretFollows()
    | CMD_NEWLINE() => CaretStays()
    | CMD_TEXT_INPUT() => CaretStays()
    | CMD_OPEN_SEARCH() => CaretStays()
    | CMD_CLOSE_TAB() => CaretStays()
    | CMD_NEW_TAB() => CaretStays()
    | CMD_NEW_FILE() => CaretStays()
    | CMD_NEW_FOLDER() => CaretStays()
    | CMD_TOGGLE_VIEW() => CaretStays()
    | CMD_ESCAPE() => CaretStays()
    | CMD_WORD_LEFT() => CaretFollows()
    | CMD_WORD_RIGHT() => CaretFollows()
    | CMD_SELECT_WORD_LEFT() => CaretFollows()
    | CMD_SELECT_WORD_RIGHT() => CaretFollows()
    | CMD_DELETE_WORD_LEFT() => CaretFollows()
    | CMD_DELETE_WORD_RIGHT() => CaretFollows()
    | CMD_DOC_START() => CaretFollows()
    | CMD_DOC_END() => CaretFollows()
    | CMD_SELECT_DOC_START() => CaretFollows()
    | CMD_SELECT_DOC_END() => CaretFollows()
    | CMD_PAGE_UP() => CaretFollows()
    | CMD_PAGE_DOWN() => CaretFollows()
    | CMD_SELECT_PAGE_UP() => CaretFollows()
    | CMD_SELECT_PAGE_DOWN() => CaretFollows()
    | CMD_NEXT_TAB() => CaretStays()
    | CMD_PREV_TAB() => CaretStays()
    | CMD_NAV_BACK() => CaretStays()
    | CMD_NAV_FORWARD() => CaretStays()
    | CMD_OPEN_DOC_SEARCH() => CaretStays()
    | CMD_KILL_LINE() => CaretFollows()
    | CMD_RELOAD_KEYBINDINGS() => CaretStays()
    | CMD_DOC_FONT_INCREASE() => CaretStays()
    | CMD_DOC_FONT_DECREASE() => CaretStays()
    | CMD_SPLIT_TOGGLE() => CaretStays()
    | CMD_PARA_UP() => CaretFollows()
    | CMD_PARA_DOWN() => CaretFollows()
    | CMD_SELECT_PARA_UP() => CaretFollows()
    | CMD_SELECT_PARA_DOWN() => CaretFollows()

fun letter_code(k: Letter): int =
    case+ k of
    | LNone() => 0
    | LA() => 97
    | LB() => 98
    | LC() => 99
    | LE() => 101
    | LF() => 102
    | LI() => 105
    | LK() => 107
    | LN() => 110
    | LO() => 111
    | LP() => 112
    | LS() => 115
    | LSup() => 83
    | LT() => 116
    | LV() => 118
    | LW() => 119
    | LX() => 120
    | LY() => 121
    | LZ() => 122

implement letter_of(n) =
    if n = 97 then
        LA
    else if n = 98 then
        LB
    else if n = 99 then
        LC
    else if n = 101 then
        LE
    else if n = 102 then
        LF
    else if n = 105 then
        LI
    else if n = 107 then
        LK
    else if n = 110 then
        LN
    else if n = 111 then
        LO
    else if n = 112 then
        LP
    else if n = 115 then
        LS
    else if n = 83 then
        LSup
    else if n = 116 then
        LT
    else if n = 118 then
        LV
    else if n = 119 then
        LW
    else if n = 120 then
        LX
    else if n = 121 then
        LY
    else if n = 122 then
        LZ
    else
        LNone

implement is_letter(a, b) = letter_code(a) = letter_code(b)
