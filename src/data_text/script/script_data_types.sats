staload "data_text/script/script_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "effect/need.sats"

datatype ScriptDataStatus =
      ScriptDataReady
    | ScriptDataInvalid
    | ScriptDataCapacity

datatype ScriptFailure =
      ScriptIo
    | ScriptHeader
    | ScriptRanges
    | ScriptCapacity

typedef ScriptError = @{
    reason = ScriptFailure,
    (* the door's reason: the reader's for a read error, IngressMalformed for a bad table,
       IngressTooLarge for one past the validation budget *)
    cause = IngressError
}

(* Work budget of the script-data validation (scalar checks, charged per row): exceeding it
   answers ScriptDataCapacity. *)
macdef SCRIPT_DATA_WORK_BUDGET = 268435456

datavtype ScriptData =
    ScriptData of (PropertyMap(7), ScriptExtensions)

datavtype ScriptDataRead =
      ScriptDataAccepted of ScriptData
    | ScriptDataRejected of ScriptError
