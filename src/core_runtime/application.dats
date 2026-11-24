#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "ingress/ingress.sats"
staload "os/fs_buf.sats"
staload "os/fs.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "ui_workspace/application/ui.sats"
staload "core_runtime/event_loop.sats"
staload "core_runtime/application.sats"
staload "core_runtime/text_engine_startup.sats"
staload "core_runtime/performance.sats"

(* The first argument is a vault only when it names an existing directory;
   anything else (an option such as --help, a missing path) is reported and the
   last active vault is used, so it is never registered as a vault. *)
fun vault_at(pf: !Ingress | cwd: !Buf, use_arg: bool): string =
  if use_arg then let
    (* The working directory is validated by workspace_path; no result here. *)
    val () = seen_buf(cwd)
    val arg = c_argv(1)
  in
    if ingress_is_dir(pf | arg) then arg
    else let
      val () = println!("event=vault_argument status=rejected reason=not_a_directory path=", arg)
    in "" end
  end else ""

fun workspace_path(pf: !Ingress | ): string = let
  var cwd: Buf = buf_make(4096)
  val count = c_cwd_buf(cwd, 4095)
  val size = if count > 0 then count else 0
  val fitted = buf_set_len_checked(cwd, size)
  val () = if fitted then ()
    else let
      val () = println!("event=cwd status=failed reason=length_outside_capacity")
    in buf_clear(cwd) end
  val () = buf_terminate(cwd)
  val has_vault = c_argc() > 1
  val path = vault_at(pf | cwd, has_vault)
  val () = buf_free(cwd)
in
  path
end

fun run_workspace(pf: !Ingress | p: !Plat, r: !Rend, path: string): [r:nat | r <= 1] int(r) = let
  val app = app_open(pf | path)
  val font = font_open()
  val ready = workspace_font_start(font)
  val () = if ready then event_loop_run(pf | p, app, font, r, ready)
    else println!("event=workspace status=failed reason=text_engine")
  val () = font_free(font)
  val () = app_free(pf | app)
in
  if ready then 1 else 0
end

(* 1: the session ran; 0: the text engine could not start. *)
implement application_run(pf | p, r) = let
  val () = performance_runtime_init()
in
  run_workspace(pf | p, r, workspace_path(pf | ))
end
