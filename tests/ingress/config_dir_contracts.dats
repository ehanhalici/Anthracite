(* The runner of tests/ingress/verify_config_dir.py: with the configuration directory the script
   names (ANTHRACITE_CONFIG_DIR) it saves the active vault and reads the preferences, and prints how
   the preferences ended. The script looks at the log and at the disk afterwards. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "ingress/ingress.sats"
staload "config/conf.sats"
staload "core_runtime/config_io.sats"

fun lack_name(why: ConfigLack): string =
    case+ why of
    | ConfigNoDirectory() => "no_directory"
    | ConfigNoFile() => "no_file"
    | ConfigEmpty() => "empty"
    | ConfigRefused() => "refused"

fun prefs_end(pf: !Ingress | ): string = let
    var session: Session = session_none()
    val read = config_load_prefs(pf | session)
    val () = session_free(session)
in
    case+ read of
    | ~PrefsLoaded() => "loaded"
    | ~PrefsLacking(why) => lack_name(why)
end

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val () = config_set_active_vault(pf | "/config-dir-contracts/vault")
    val ended = prefs_end(pf | )
    val () = println!("event=config_dir_contract prefs=", ended)
    prval () = ingress_close(pf)
in
    println!("event=config_dir_contract buf_errors=", test_miss(ieq(before, mem_live())))
end
