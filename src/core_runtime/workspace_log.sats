staload "search/literal/literal_search.sats"

(* The log of the workspace (ui_workspace/application): its files say what happened, the line is
   written here, at once. *)

(* A step on a note that did not take effect, named as the log names it. *)
datatype NoteFault =
    | NoteNotLoaded
    | NoteNotSaved
    (* the unsaved copy, and the note's base kept beside it *)
    | NoteCopyNotKept
    | NoteBaseNotKept
    (* an untitled note without a free name; a text kept beside the note not written *)
    | NoteNotNamed
    | NoteNotCopied

fun note_fault_log(what: NoteFault, path: string):<!wrt> void
(* The line of a case map that is none; nothing for a sound one. Workers call it too. *)
fun case_map_log(state: CaseMapState): void
(* The vault about to be opened. *)
fun vault_switch_log(vault: string):<!wrt> void
(* The state the editor goes to (editor_fsm_name). *)
fun editor_state_log(state: string):<!wrt> void
