#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "data_text/caret/caret_step.sats"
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

implement cmd_of_code(n) =
    case+ n of
    | 1 => CMD_CARET_LEFT
    | 2 => CMD_CARET_RIGHT
    | 3 => CMD_CARET_UP
    | 4 => CMD_CARET_DOWN
    | 5 => CMD_CARET_LINE_START
    | 6 => CMD_CARET_LINE_END
    | 7 => CMD_BACKSPACE
    | 8 => CMD_DELETE
    | 9 => CMD_SELECT_ALL
    | 10 => CMD_DELETE_SELECTION
    | 11 => CMD_COLLAPSE_SELECTION
    | 12 => CMD_COPY
    | 13 => CMD_PASTE
    | 14 => CMD_CUT
    | 15 => CMD_SAVE
    | 16 => CMD_UNDO
    | 17 => CMD_REDO
    | 18 => CMD_WRAP_BOLD
    | 19 => CMD_WRAP_ITALIC
    | 20 => CMD_WRAP_WIKILINK
    | 21 => CMD_SELECT_LEFT
    | 22 => CMD_SELECT_RIGHT
    | 23 => CMD_SELECT_UP
    | 24 => CMD_SELECT_DOWN
    | 25 => CMD_SELECT_LINE_START
    | 26 => CMD_SELECT_LINE_END
    | 28 => CMD_INDENT
    | 30 => CMD_NEWLINE
    | 31 => CMD_TEXT_INPUT
    | 35 => CMD_OPEN_SEARCH
    | 36 => CMD_CLOSE_TAB
    | 37 => CMD_NEW_TAB
    | 38 => CMD_NEW_FILE
    | 39 => CMD_NEW_FOLDER
    | 40 => CMD_TOGGLE_VIEW
    | 41 => CMD_ESCAPE
    | 43 => CMD_WORD_LEFT
    | 44 => CMD_WORD_RIGHT
    | 45 => CMD_SELECT_WORD_LEFT
    | 46 => CMD_SELECT_WORD_RIGHT
    | 47 => CMD_DELETE_WORD_LEFT
    | 48 => CMD_DELETE_WORD_RIGHT
    | 49 => CMD_DOC_START
    | 50 => CMD_DOC_END
    | 51 => CMD_SELECT_DOC_START
    | 52 => CMD_SELECT_DOC_END
    | 53 => CMD_PAGE_UP
    | 54 => CMD_PAGE_DOWN
    | 55 => CMD_SELECT_PAGE_UP
    | 56 => CMD_SELECT_PAGE_DOWN
    | 57 => CMD_NEXT_TAB
    | 58 => CMD_PREV_TAB
    | 59 => CMD_NAV_BACK
    | 60 => CMD_NAV_FORWARD
    | 61 => CMD_OPEN_DOC_SEARCH
    | 62 => CMD_KILL_LINE
    | 63 => CMD_RELOAD_KEYBINDINGS
    | 64 => CMD_DOC_FONT_INCREASE
    | 65 => CMD_DOC_FONT_DECREASE
    | 66 => CMD_SPLIT_TOGGLE
    | 67 => CMD_PARA_UP
    | 68 => CMD_PARA_DOWN
    | 69 => CMD_SELECT_PARA_UP
    | 70 => CMD_SELECT_PARA_DOWN
    | _ => CMD_NONE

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

implement cmd_caret_motion(k) =
    if is_cmd(k, CMD_CARET_LEFT) then
        Some_vt(move_by(StepLeft))
    else if is_cmd(k, CMD_CARET_RIGHT) then
        Some_vt(move_by(StepRight))
    else if is_cmd(k, CMD_WORD_LEFT) then
        Some_vt(move_by(StepWordLeft))
    else if is_cmd(k, CMD_WORD_RIGHT) then
        Some_vt(move_by(StepWordRight))
    else if is_cmd(k, CMD_DOC_START) then
        Some_vt(move_by(StepTextStart))
    else if is_cmd(k, CMD_DOC_END) then
        Some_vt(move_by(StepTextEnd))
    else if is_cmd(k, CMD_SELECT_LEFT) then
        Some_vt(select_by(StepLeft))
    else if is_cmd(k, CMD_SELECT_RIGHT) then
        Some_vt(select_by(StepRight))
    else if is_cmd(k, CMD_SELECT_WORD_LEFT) then
        Some_vt(select_by(StepWordLeft))
    else if is_cmd(k, CMD_SELECT_WORD_RIGHT) then
        Some_vt(select_by(StepWordRight))
    else if is_cmd(k, CMD_SELECT_DOC_START) then
        Some_vt(select_by(StepTextStart))
    else if is_cmd(k, CMD_SELECT_DOC_END) then
        Some_vt(select_by(StepTextEnd))
    else
        None_vt()

implement cmd_caret_cut(k) =
    if is_cmd(k, CMD_BACKSPACE) then
        Some_vt(StepLeft)
    else if is_cmd(k, CMD_DELETE) then
        Some_vt(StepRight)
    else if is_cmd(k, CMD_DELETE_WORD_LEFT) then
        Some_vt(StepWordLeft)
    else if is_cmd(k, CMD_DELETE_WORD_RIGHT) then
        Some_vt(StepWordRight)
    else
        None_vt()
