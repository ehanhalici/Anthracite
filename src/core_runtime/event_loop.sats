staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "ui_workspace/application/ui.sats"

fun event_loop_run(pf: !Ingress | p: !Plat, a: !App, f: !Font, r: !Rend, loaded: bool): void
