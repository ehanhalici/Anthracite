staload "ui_workspace/common/ui_common.sats"

datatype EditorStateKind =
    | EditorIdle
    | EditorTyping
    | EditorSelecting
    | EditorPrompt
    | EditorMenu
    | EditorSplitDrag

datatype EditorActionKind =
    | EditorNoAction
    | EditorTypeKey
    | EditorFocusPrompt
    | EditorDismissPrompt
    | EditorOpenMenu
    | EditorDismissMenu
    | EditorStartSelect
    | EditorUpdateSelect
    | EditorStartSplitDrag
    | EditorEndSplitDrag
    | EditorEscape

(* Flat values: no GC-dependent constructor boxes on a transition. Only fields
   selected by kind are meaningful. Builders initialize the remaining fields. What a selection or a
   divider drag spans lives with its owner (the document, the pressed point), not here. *)
typedef EditorState = @{
    kind = EditorStateKind,
    prompt = PromptKind,
    menu = MenuKind
}

typedef EditorAction = @{
    kind = EditorActionKind,
    prompt = PromptKind,
    menu = MenuKind
}

fun editor_state(kind: EditorStateKind, prompt: PromptKind, menu: MenuKind):<> EditorState
fun editor_action(kind: EditorActionKind, prompt: PromptKind, menu: MenuKind):<> EditorAction

macdef StateIdle() = editor_state(EditorIdle(), PromptNone(), MenuNone())
macdef StateTyping() = editor_state(EditorTyping(), PromptNone(), MenuNone())
macdef StateSelecting() = editor_state(EditorSelecting(), PromptNone(), MenuNone())
macdef StatePrompt(p) = editor_state(EditorPrompt(), ,(p), MenuNone())
macdef StateMenu(m) = editor_state(EditorMenu(), PromptNone(), ,(m))
macdef StateSplitDrag() = editor_state(EditorSplitDrag(), PromptNone(), MenuNone())
macdef ActNone() = editor_action(EditorNoAction(), PromptNone(), MenuNone())
macdef ActTypeKey() = editor_action(EditorTypeKey(), PromptNone(), MenuNone())
macdef ActFocusPrompt(p) = editor_action(EditorFocusPrompt(), ,(p), MenuNone())
macdef ActDismissPrompt() = editor_action(EditorDismissPrompt(), PromptNone(), MenuNone())
macdef ActOpenMenu(m) = editor_action(EditorOpenMenu(), PromptNone(), ,(m))
macdef ActDismissMenu() = editor_action(EditorDismissMenu(), PromptNone(), MenuNone())
macdef ActStartSelect() = editor_action(EditorStartSelect(), PromptNone(), MenuNone())
macdef ActUpdateSelect() = editor_action(EditorUpdateSelect(), PromptNone(), MenuNone())
macdef ActStartSplitDrag() = editor_action(EditorStartSplitDrag(), PromptNone(), MenuNone())
macdef ActEndSplitDrag() = editor_action(EditorEndSplitDrag(), PromptNone(), MenuNone())
macdef ActEscape() = editor_action(EditorEscape(), PromptNone(), MenuNone())

fun editor_fsm_name(st: EditorState):<> string
fun editor_fsm_step(st: EditorState, act: EditorAction):<> EditorState
fun editor_fsm_is_editing(st: EditorState):<> bool
fun editor_fsm_is_modal(st: EditorState):<> bool
(* True when the scripted transitions reach the expected editing / modal states. *)
fun editor_fsm_selftest():<> bool
