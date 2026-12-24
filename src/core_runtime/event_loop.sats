staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "win/win.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"
staload "ui_workspace/application/ui.sats"

fun event_loop_run(pf: !Ingress | p: !Plat, a: !App, f: !Font, r: !Rend):<1> void
