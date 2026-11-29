#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "core_render/render.sats"
staload "font/text/font_text_abi_airlock.sats"

implement native_text_raw_width(f, r, b, n) = font_width(f, r, buf_ptr(b), n)
