(* The workspace's font start (core_runtime/text_engine_startup) reads the environment and
   fontconfig through ingress: a harness opens its own capability for it (tests may; in the
   program only src/main.dats opens one). Needs data_font/resources/font.sats and
   core_runtime/text_engine_startup.sats staloaded by the includer. *)
staload "effect/need.sats"
staload "ingress/ingress.sats"

fun test_font_start(f: !Font): bool = let
    val (pf | ()) = ingress_open()
    val started = engine_ready(workspace_font_start(pf | f))
    prval () = ingress_close(pf)
in
    started
end
