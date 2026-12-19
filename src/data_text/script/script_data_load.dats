#include "data_text/script/script_data_internal.hats"

fn error_of(e: PropertyError):<> ScriptError =
    case+ e.failure of
    | PropertyIo() => @{reason = ScriptIo(), detail = e.code}
    | PropertyHeader() => @{reason = ScriptHeader(), detail = 0}
    | PropertyRanges() => @{reason = ScriptRanges(), detail = 0}

fn reject(s: PropertyMap(7), e: ScriptExtensions, reason: ScriptFailure):<1> ScriptDataRead = let
    val () = property_dispose(s)
    and () = script_extensions_dispose(e)
in
    ScriptDataRejected(@{reason = reason, detail = 0})
end

implement script_data_make(s, e) =
    case+ script_data_check(s, e) of
    | ScriptDataReady() => ScriptDataAccepted(ScriptData(s, e))
    | ScriptDataInvalid() => reject(s, e, ScriptRanges())
    | ScriptDataCapacity() => reject(s, e, ScriptCapacity())

fn extensions(s: PropertyMap(7), input: TextFileResult):<1> ScriptDataRead =
    case+ script_extensions_load(input) of
    | ~ScriptExtensionsAccepted(e) => script_data_make(s, e)
    | ~ScriptExtensionsRejected(e) => let
            val () = property_dispose(s)
        in
            ScriptDataRejected(error_of(e))
        end

implement script_data_load(scripts, ext) =
    case+ property_load(scripts, ScriptProperty()) of
    | ~PropertyRejected(e) => let
            val () = text_file_free(ext)
        in
            ScriptDataRejected(error_of(e))
        end
    | ~PropertyLoaded(s) => extensions(s, ext)

implement script_data_dispose(data) = let
    val+ ~ScriptData(s, e) = data
in
    property_dispose(s);
    script_extensions_dispose(e)
end
