#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "os/diag.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "config/conf.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "core_runtime/config_io.sats"

(* The largest configuration file read (a session with many tabs stays far below). *)
macdef CONFIG_FILE_MAX_BYTES = 10000000
macdef CONFIG_PATH_BYTES = 256

implement config_read(pf | path) =
    case+ ingress_read_file(pf | path, CONFIG_FILE_MAX_BYTES) of
    | ~FileBytes(b) =>
        if buf_len(b) > 0 then
            ConfigBytes(b)
        else let
            val () = buf_free(b)
        in
            ConfigLacking(ConfigEmpty())
        end
    | ~FileMissing() => ConfigLacking(ConfigNoFile())
    | ~FileRejected(e) => let
            val () = ingress_reject("config.file", e, "config_missing")
        in
            ConfigLacking(ConfigRefused())
        end

fn reason_error(why: ConfReason):<> IngressError =
    case+ why of
    | ConfAbsent() => IngressMissing()
    | ConfNotNumber() => IngressMalformed()
    | ConfOutOfRange() => IngressOutOfRange()
    | ConfMalformed() => IngressMalformed()

fun log_rejects{n:nat} .<n>. (rj: ConfRejects(n)):<1> void =
    case+ rj of
    | ~ConfRejectsNil() => ()
    | ~ConfRejectsCons(kind, why, fallback, rest) => let
            val () = ingress_reject(kind, reason_error(why), fallback)
        in
            log_rejects(rest)
        end

implement config_log_rejects(rj) = log_rejects(rj)

(* What a configuration file holds against the bytes it is to hold. *)
datavtype FileAgainst =
    | FileHoldsThem of ()
    (* other bytes, or no file *)
    | FileDiffers of ()
    | FileUnread of (IngressError)

fn file_against(pf: !Ingress | path: string, b: !Buf):<1> FileAgainst =
    case+ ingress_read_file(pf | path, CONFIG_FILE_MAX_BYTES) of
    | ~FileBytes(now) => let
            val same = buffer_equal_from(now, b, 0)
            val () = buf_free(now)
        in
            if same then FileHoldsThem() else FileDiffers()
        end
    | ~FileMissing() => FileDiffers()
    | ~FileRejected(e) => FileUnread(e)

fn write_checked(pf: !Ingress | event: string, path: string, b: !Buf):<1> void =
    case+ ingress_write_file(pf | path, b) of
    | ~EffectDone() => ()
    | ~EffectFailed(_) => report_failure(event, path)

(* Whether a configuration path was built: without a configuration directory (none could be made)
   there is none (logged), and nothing is read or saved: the session goes on with the defaults. *)
datatype ConfigPlace =
    | ConfigPlaced
    | ConfigNoPlace

(* <config dir>/<name> into dst (empty when there is no place). *)
fn config_path(pf: !Ingress | name: string, dst: &Buf >> Buf):<1> ConfigPlace =
    case+ ingress_config_dir(pf | dst) of
    | ~EffectDone() => let
            val () = buffer_append_string(dst, name)
        in
            ConfigPlaced()
        end
    | ~EffectFailed(why) => let
            val () = println!(
                "event=config_dir status=failed reason=",
                ingress_error_name(why),
                " fallback=defaults_not_saved"
            )
            val () = buffer_clear(dst)
        in
            ConfigNoPlace()
        end

(* The file whose path a path builder left in path. *)
fn read_placed(pf: !Ingress | placed: ConfigPlace, path: !Buf):<1> ConfigRead =
    case+ placed of
    | ConfigPlaced() => config_read(pf | buffer_c_string(path))
    | ConfigNoPlace() => ConfigLacking(ConfigNoDirectory())

(* The configuration file <config dir>/<name>. *)
fn config_file(pf: !Ingress | name: string):<1> ConfigRead = let
    var path = buf_make(CONFIG_PATH_BYTES)
    val placed = config_path(pf | name, path)
    val r = read_placed(pf | placed, path)
    val () = buf_free(path)
in
    r
end

(* The bytes of vaults.json (empty when there is none). *)
fn vaults_bytes(pf: !Ingress | ):<1> Buf =
    case+ config_file(pf | "/vaults.json") of
    | ~ConfigBytes(b) => b
    | ~ConfigLacking(_) => buf_make(1)

implement config_active_vault(pf | ) = let
    val b = buf_index_open(vaults_bytes(pf | ))
    val found = conf_active_vault(b)
    val () = bufn_free(b)
in
    found
end

implement config_list_vaults(pf | paths, names, meta) = let
    val b = buf_index_open(vaults_bytes(pf | ))
    val count = conf_vaults(b, paths, names, meta)
    val () = bufn_free(b)
in
    count
end

fn write_vaults_json(pf: !Ingress | path: string, vault: string):<1> void = let
    val b = buf_index_open(vaults_bytes(pf | ))
    val json = conf_vaults_json(b, vault)
    val () = bufn_free(b)
in
    case+ json of
    | ~Some_vt(j) => let
            val () = write_checked(pf | "vault_config_save", path, j)
        in
            buf_free(j)
        end
    | ~None_vt() =>
        println!("event=vault_config_save status=rejected reason=broken_vault_table path=", path)
end

implement config_set_active_vault(pf | vault) = let
    var path = buf_make(CONFIG_PATH_BYTES)
    val place = config_path(pf | "/vaults.json", path)
    val p = buffer_c_string(path)
    val () = (
        case+ place of
        | ConfigPlaced() => write_vaults_json(pf | p, vault)
        | ConfigNoPlace() => ()
    )
in
    buf_free(path)
end

(* <config dir>/<vault dir>/session.json; the vault directory is made when it is new.
   ConfigNoPlace without a configuration directory. *)
fn session_path(pf: !Ingress | vault: string, dst: &Buf >> Buf):<1> ConfigPlace =
    case+ config_path(pf | "/", dst) of
    | ConfigNoPlace() => ConfigNoPlace()
    | ConfigPlaced() => let
            val b = buf_index_open(vaults_bytes(pf | ))
            val () = conf_vault_dir_name(b, vault, dst)
            val () = bufn_free(b)
            val () = (
                case+ ingress_ensure_dir(pf | buffer_c_string(dst)) of
                | ~EffectDone() => ()
                | ~EffectFailed(_) => report_failure("vault_dir_create", buffer_c_string(dst))
            )
            val () = buffer_append_string(dst, "/session.json")
        in
            ConfigPlaced()
        end

implement config_load_session(pf | vault) = let
    var path = buf_make(CONFIG_PATH_BYTES)
    val placed = session_path(pf | vault, path)
    val r = read_placed(pf | placed, path)
    val () = buf_free(path)
in
    case+ r of
    | ~ConfigLacking(_) => session_missing()
    | ~ConfigBytes(bytes) => let
            val b = buf_index_open(bytes)
            var rj: ConfRejectList = ConfRejectsNil()
            val s = config_parse(b, rj)
            val () = bufn_free(b)
            val () = config_log_rejects(rj)
        in
            s
        end
end

implement config_save_session(pf | vault, view, tab_pane, open_dirs, ts) = let
    var path = buf_make(CONFIG_PATH_BYTES)
    val place = session_path(pf | vault, path)
in
    case+ place of
    | ConfigPlaced() => let
            val json = conf_session_json(view, tab_pane, open_dirs, ts)
            val p = buffer_c_string(path)
            val () = (
                case+ file_against(pf | p, json) of
                | ~FileHoldsThem() => ()
                | ~FileDiffers() => write_checked(pf | "session_save", p, json)
                (* a session that cannot be read tells nothing: it is replaced *)
                | ~FileUnread(_) => write_checked(pf | "session_save", p, json)
            )
            val () = buf_free(json)
        in
            buf_free(path)
        end
    | ConfigNoPlace() => buf_free(path)
end

implement config_load_prefs(pf | s) =
    case+ config_file(pf | "/config.json") of
    | ~ConfigLacking(lack) => PrefsLacking(lack)
    | ~ConfigBytes(bytes) => let
            val b = buf_index_open(bytes)
            var rj: ConfRejectList = ConfRejectsNil()
            val p = prefs_parse(b, rj)
            val () = bufn_free(b)
            val () = config_log_rejects(rj)
            val () = s := session_with_prefs(s, p)
        in
            PrefsLoaded()
        end

fn tree_sort_in(bytes: Buf):<1> TreeSort = let
    val b = buf_index_open(bytes)
    var rj: ConfRejectList = ConfRejectsNil()
    val sort = prefs_tree_sort(b, rj)
    val () = bufn_free(b)
    val () = config_log_rejects(rj)
in
    sort
end

implement config_load_tree_sort(pf | ) =
    case+ config_file(pf | "/config.json") of
    | ~ConfigLacking(_) => SortNameAsc
    | ~ConfigBytes(bytes) => tree_sort_in(bytes)

(* The choices of config.json with the rejected fields found while reading them (none when there
   is no file): the caller logs them or lets them go. *)
fn choices_in(bytes: Buf):<1> @(TreeSort, RunPrefs, ConfRejectList) = let
    val b = buf_index_open(bytes)
    var rj: ConfRejectList = ConfRejectsNil()
    val sort = prefs_tree_sort(b, rj)
    val run = prefs_run(b, rj)
    val () = bufn_free(b)
    val found: ConfRejectList = rj
in
    @(sort, run, found)
end

fn choices_read(pf: !Ingress | ):<1> @(TreeSort, RunPrefs, ConfRejectList) =
    case+ config_file(pf | "/config.json") of
    | ~ConfigLacking(_) => @(SortNameAsc, run_prefs_default(), ConfRejectsNil())
    | ~ConfigBytes(bytes) => choices_in(bytes)

implement config_load_choices(pf | ) = let
    val @(sort, run, found) = choices_read(pf | )
    val () = config_log_rejects(found)
in
    @(sort, run)
end

implement config_load_choices_quiet(pf | ) = let
    val @(sort, run, found) = choices_read(pf | )
    val () = conf_rejects_free(found)
in
    @(sort, run)
end

implement config_save_prefs(pf | font_px, doc_font_px, sidew, sort, run) = let
    var path = buf_make(CONFIG_PATH_BYTES)
    val place = config_path(pf | "/config.json", path)
    val p = buffer_c_string(path)
    val () = (
        case+ place of
        | ConfigPlaced() => let
                val json = conf_prefs_json(font_px, doc_font_px, sidew, sort, run)
                val () = (
                    case+ file_against(pf | p, json) of
                    | ~FileHoldsThem() => ()
                    | ~FileDiffers() => write_checked(pf | "prefs_save", p, json)
                    (* a file that is there but was refused (unreadable, too large) holds choices
                       this session never saw, so it is left as it is *)
                    | ~FileUnread(e) => ingress_reject("config.prefs", e, "prefs_not_saved")
                )
            in
                buf_free(json)
            end
        | ConfigNoPlace() => ()
    )
in
    buf_free(path)
end

(* dst stays empty when there is no place. *)
implement config_keybindings_path(pf | dst) =
    case+ config_path(pf | "/keybindings.json", dst) of
    | ConfigPlaced() => ()
    | ConfigNoPlace() => ()

fn write_default_keybindings(pf: !Ingress | path: string):<1> void = let
    var json = buf_make(8192)
    val () = keymap_default_json(json)
    val () = write_checked(pf | "keybindings_init", path, json)
in
    buf_free(json)
end

implement config_load_keybindings(pf | km) = let
    val () = keymap_load_defaults(km)
    var path = buf_make(CONFIG_PATH_BYTES)
    val placed = config_path(pf | "/keybindings.json", path)
    val p = buffer_c_string(path)
    val r = read_placed(pf | placed, path)
    val () = (
        case+ r of
        | ~ConfigBytes(bytes) => let
                val b = buf_index_open(bytes)
                var rj: ConfRejectList = ConfRejectsNil()
                val () = conf_keybindings_apply(b, km, rj)
                val () = bufn_free(b)
            in
                config_log_rejects(rj)
            end
        | ~ConfigLacking(lack) => (
                case+ lack of
                | ConfigNoFile() => write_default_keybindings(pf | p)
                | ConfigNoDirectory() => ()
                | ConfigEmpty() => () (* the user's file, empty, is left as it is *)
                | ConfigRefused() => ()
            )
    )
in
    buf_free(path)
end
