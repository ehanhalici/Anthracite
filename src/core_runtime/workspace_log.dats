#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "os/diag.sats"
staload "search/literal/literal_search.sats"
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

implement case_map_log(state) =
    case+ state of
    | CaseMapSound() => ()
    | CaseMapBroken() => println!("event=literal_case_open status=rejected reason=invalid_table")

implement vault_switch_log(vault) = log_info("APP", "switch_to_vault", vault)

implement editor_state_log(state) = log_debug("FSM", "transition", state)
