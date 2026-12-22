staload "data_text/caret/caret_step.sats"

datatype Cmd =
    | CMD_NONE
    | CMD_CARET_LEFT
    | CMD_CARET_RIGHT
    | CMD_CARET_UP
    | CMD_CARET_DOWN
    | CMD_CARET_LINE_START
    | CMD_CARET_LINE_END
    | CMD_BACKSPACE
    | CMD_DELETE
    | CMD_SELECT_ALL
    | CMD_DELETE_SELECTION
    | CMD_COLLAPSE_SELECTION
    | CMD_COPY
    | CMD_PASTE
    | CMD_CUT
    | CMD_SAVE
    | CMD_UNDO
    | CMD_REDO
    | CMD_WRAP_BOLD
    | CMD_WRAP_ITALIC
    | CMD_WRAP_WIKILINK
    | CMD_SELECT_LEFT
    | CMD_SELECT_RIGHT
    | CMD_SELECT_UP
    | CMD_SELECT_DOWN
    | CMD_SELECT_LINE_START
    | CMD_SELECT_LINE_END
    | CMD_INDENT
    | CMD_NEWLINE
    | CMD_TEXT_INPUT
    | CMD_OPEN_SEARCH
    | CMD_CLOSE_TAB
    | CMD_NEW_TAB
    | CMD_NEW_FILE
    | CMD_NEW_FOLDER
    | CMD_TOGGLE_VIEW
    | CMD_ESCAPE
    | CMD_WORD_LEFT
    | CMD_WORD_RIGHT
    | CMD_SELECT_WORD_LEFT
    | CMD_SELECT_WORD_RIGHT
    | CMD_DELETE_WORD_LEFT
    | CMD_DELETE_WORD_RIGHT
    | CMD_DOC_START
    | CMD_DOC_END
    | CMD_SELECT_DOC_START
    | CMD_SELECT_DOC_END
    | CMD_PAGE_UP
    | CMD_PAGE_DOWN
    | CMD_SELECT_PAGE_UP
    | CMD_SELECT_PAGE_DOWN
    | CMD_NEXT_TAB
    | CMD_PREV_TAB
    | CMD_NAV_BACK
    | CMD_NAV_FORWARD
    | CMD_OPEN_DOC_SEARCH
    | CMD_KILL_LINE
    | CMD_RELOAD_KEYBINDINGS
    | CMD_DOC_FONT_INCREASE
    | CMD_DOC_FONT_DECREASE
    | CMD_SPLIT_TOGGLE
    | CMD_PARA_UP
    | CMD_PARA_DOWN
    | CMD_SELECT_PARA_UP
    | CMD_SELECT_PARA_DOWN

(* The stable number of a command: 0 (none) to CMD_CODE_LAST. *)
#define CMD_CODE_LAST 70
fun cmd_code(k: Cmd):<> [r:nat | r <= CMD_CODE_LAST] int(r)
(* CMD_NONE for a number no command has (27, 29, 32 to 34, 42). *)
fun cmd_of_code(n: natLte(CMD_CODE_LAST)):<> Cmd
fun is_cmd(a: Cmd, b: Cmd):<> bool

(* The commands that mean the same in the note and in a one-line box: a caret motion, and a delete
   key (what it removes when nothing is selected). *)
fun cmd_caret_motion(k: Cmd):<1> Option_vt(CaretMotion)
fun cmd_caret_cut(k: Cmd):<> Option_vt(CaretStep)

(* What a command does to the view of the document it runs on (cmd_caret_effect). *)
datatype CaretEffect =
    | CaretFollows
    | CaretStays

fun cmd_caret_effect(k: Cmd):<> CaretEffect

datatype Letter =
    | LNone
    | LA
    | LB
    | LC
    | LE
    | LF
    | LI
    | LK
    | LN
    | LO
    | LP
    | LS
    | LSup
    | LT
    | LV
    | LW
    | LX
    | LY
    | LZ
