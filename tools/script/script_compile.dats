#include "script_compile_internal.hats"
staload "os/process.sats"

implement main0() =
    if argument_count() <> 6 then
        exit(2)
    else
        case+ script_aliases_read(argument_at(1)) of
        | ~None_vt() => exit(1)
        | ~Some_vt(aliases) => let
                val scripts = script_source_compile(aliases, argument_at(2), argument_at(4))
                val extensions = script_extensions_compile(aliases, argument_at(3), argument_at(5))
                val () = script_aliases_dispose(aliases)
                val () = println!(
                    "event=script_compile scripts_ready=",
                    scripts,
                    " extensions_ready=",
                    extensions
                )
            in
                if scripts andalso extensions then () else exit(1)
            end
