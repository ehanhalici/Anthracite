#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "os/diag.sats"
staload "core_runtime/workspace_log.sats"

fn note_fault_name(what: NoteFault):<> string =
    case+ what of
    | NoteNotLoaded() => "doc_load"
    | NoteNotSaved() => "doc_save"
    | NoteCopyNotKept() => "note_unsaved_copy"
    | NoteBaseNotKept() => "note_base_save"
    | NoteNotNamed() => "note_name"
    | NoteNotCopied() => "note_copy"

implement note_fault_log(what, path) = report_failure(note_fault_name(what), path)

implement vault_switch_log(vault) = log_info("APP", "switch_to_vault", vault)

implement editor_state_log(state) = log_debug("FSM", "transition", state)
