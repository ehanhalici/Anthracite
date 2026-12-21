#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "ui_workspace/application/ui.sats"
staload "core_runtime/event_loop.sats"
staload "core_runtime/application.sats"
staload "core_runtime/text_engine_startup.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/work_publish.sats"

(* The first argument is a vault only when it names an existing directory;
   anything else (an option such as --help, a missing path) is reported and the
   last active vault is used, so it is never registered as a vault. *)
fn vault_at(pf: !Ingress | vault: Option_vt(string)):<1> string =
    case+ vault of
    | ~Some_vt(arg) =>
        if ingress_is_dir(pf | arg) then
            arg
        else let
            val () =
                println!("event=vault_argument status=rejected reason=not_a_directory path=", arg)
        in
            ""
        end
    | ~None_vt() => ""

fn run_workspace(pf: !Ingress | p: !Plat, r: !Rend, path: string):<1> [r:nat | r <= 1] int(r) = let
    val app = app_open(pf | path)
    val font = font_open()
    val ready = engine_ready(workspace_font_start(pf | font))
    val () =
        if ready then
            event_loop_run(pf | p, app, font, r)
        else
            println!("event=workspace status=failed reason=text_engine")
    val () = font_work_publish(font)
    val () = font_free(font)
    val () = app_free(pf | app)
in
    if ready then 1 else 0
end

(* 1: the session ran; 0: the text engine could not start. *)
implement application_run(pf | p, r, vault) = let
    val () = performance_runtime_init()
in
    run_workspace(pf | p, r, vault_at(pf | vault))
end
