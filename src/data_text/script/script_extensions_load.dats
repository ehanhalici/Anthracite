#include "data_text/script/script_internal.hats"
staload "data_text/source/text_source.sats"
#include "foundation/nat_ix.hats"

fun header{c:nat}(b: !BufN(c)): bool =
    if bufn_capacity(b) < 16 then
        false
    else let
        val bytes = bufn_len(b)
        val count = bufn_get32(b, 2)
        and total = bufn_get32(b, 3)
    in
        ige(bytes, 16)
            andalso ieq(imod(bytes, 4), 0)
            andalso ieq(bufn_get32(b, 0), SCRIPT_EXTENSIONS_MAGIC)
            andalso ieq(bufn_get32(b, 1), PROPERTY_VERSION)
            andalso ige(count, 0)
            andalso ige(total, 0)
            andalso ile(count, idiv(isub(bytes, 16), 16))
            andalso ieq(total, isub(idiv(isub(bytes, 16), 4), imul(count, 4)))
    end

fun rejected{c:nat}(b: BufN(c), failure: PropertyFailure): ScriptExtensionsRead = let
    val () = bufn_free(b)
in
    ScriptExtensionsRejected(@{failure = failure, code = 0})
end

(* The header words fix n and m; the capacity must cover them (checked once). *)
fun sized{c:nat}(b: BufN(c)): ScriptExtensionsRead =
    if bufn_capacity(b) < 16 then
        rejected(b, PropertyHeader())
    else let
        val n = nat_ix(bufn_get32(b, 2))
        val m = nat_ix(bufn_get32(b, 3))
    in
        case+ (n, m) of
        | (~Some_vt(n), ~Some_vt(m)) =>
            if 16 + 16 * n + 4 * m <= bufn_capacity(b) then (
                if script_extensions_valid(b, n, m) then
                    ScriptExtensionsAccepted(ScriptExtensions(b, n, m))
                else
                    rejected(b, PropertyRanges())
            ) else
                rejected(b, PropertyHeader())
        | (~None_vt(), ~None_vt()) => rejected(b, PropertyHeader())
        | (~Some_vt(_), ~None_vt()) => rejected(b, PropertyHeader())
        | (~None_vt(), ~Some_vt(_)) => rejected(b, PropertyHeader())
    end

implement script_extensions_parse(b) = let
    val [c:int] t = buf_index_open(b)
in
    if not(header(t)) then
        rejected(t, PropertyHeader())
    else
        sized(t)
end

implement script_extensions_load(input) =
    case+ input of
    | ~TextFileError(code) => ScriptExtensionsRejected(@{failure = PropertyIo(), code = code})
    | ~TextFile(b) => script_extensions_parse(b)

implement script_extensions_dispose(extensions) = let
    val+ ~ScriptExtensions(b, count, total) = extensions
in
    bufn_free(b)
end
