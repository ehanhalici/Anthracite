#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/doc_pixel_ops.hats"
#include "foundation/quotient.hats"
#include "foundation/ascii_scan.hats"
#include "foundation/utf8_encoding.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef EMBEDDED_HEIGHT_ANCHOR_INITIAL_BYTES = 8
macdef BIND_ONE_REL_INITIAL_BYTES = 8
macdef BIND_ONE_FULL_INITIAL_BYTES = 8
macdef BIND_ONE_SHOWN_INITIAL_BYTES = 8
macdef BIND_ONE_DUMMY_INITIAL_BYTES = 1
macdef DRAW_NODE_IMAGE_REL_INITIAL_BYTES = 8
macdef DRAW_NODE_IMAGE_FULL_INITIAL_BYTES = 8
macdef DRAW_NODE_IMAGE_SHOWN_INITIAL_BYTES = 8
macdef DRAW_NODE_EMBED_SHOWN_INITIAL_BYTES = 8
macdef DRAW_NODE_EMBED_REL_INITIAL_BYTES = 8
macdef DRAW_NODE_EMBED_FULL_INITIAL_BYTES = 8
macdef DRAW_NODE_EMBED_ANCHOR_INITIAL_BYTES = 8
macdef CONVERT_CMD_CBUF_INITIAL_BYTES = 32
macdef DRAW_NODE_MATHB_BUFFER_INITIAL_BYTES = 64
macdef DRAW_LEAF_MATH_INLINE_BUFFER_INITIAL_BYTES = 32

staload "mem.sats"
staload "foundation/instant.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "foundation/mem_bytes.sats"
staload _ = "foundation/mem_bytes.dats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"
staload "airlock.sats"
staload "foundation/pixel.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "foundation/palette.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_work.sats"
staload "data_ast/syntax/ast_dump.sats"
staload "data_ast/document/doc_anchor.sats"
staload "data_ast/syntax/ast.sats"
staload "data_image/image.sats"
staload "data_image/img_common.sats"
staload "ui_workspace/visual/visual_plan.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_strip.sats"
staload "ui_workspace/render/ui_render.sats"
staload "ui_workspace/embed/embedded_doc.sats"
staload "ui_workspace/widgets/ui_widgets.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_ast/document/doc_geometry.sats"
staload "data_ast/document/doc_layout_cache.sats"
staload "data_ast/document/doc_layout_input.sats"
staload "data_ast/layout/layout_engine.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "data_font/resources/font_paint.sats"
staload "ui_workspace/visual/visual_paint.sats"
staload "ui_workspace/visual/visual_query.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "ui_workspace/visual/visual_decor.sats"

macdef UI_GUTTER_WIDTH = 44
macdef UI_WRAP_CELL_WIDTH = 9

(* EMBED_LEVEL_MAX (ui_render.sats) as a value. *)
#define MAX_EMBED_DEPTH 8

(* Private implementation groups share this owner and its linear representation. *)
#include "ui_workspace/render/private/ui_render/doc_byte_probe.hats"
#include "ui_workspace/render/private/ui_render/render_gate.hats"
#include "ui_workspace/render/private/ui_render/render_memo.hats"
#include "ui_workspace/render/private/ui_render/embed_work.hats"
#include "ui_workspace/render/private/ui_render/line_geometry.hats"
#include "ui_workspace/render/private/ui_render/doc_buf_push_slice.hats"
#include "ui_workspace/render/private/ui_render/embed_view_cache.hats"
#include "ui_workspace/render/private/ui_render/embed_visible_pins.hats"
#include "ui_workspace/render/private/ui_render/embed_document_cache.hats"
#include "ui_workspace/render/private/ui_render/embed_geometry.hats"
#include "ui_workspace/render/private/ui_render/image_slice_size.hats"
#include "ui_workspace/render/private/ui_render/is_latex_alpha.hats"
#include "ui_workspace/render/private/ui_render/math_layout.hats"
#include "ui_workspace/render/private/ui_render/bind_mathb_height.hats"
#include "ui_workspace/render/private/ui_render/line_y_bsearch.hats"
#include "ui_workspace/render/private/ui_render/editor_colx.hats"
#include "ui_workspace/render/private/ui_render/heading_top_pad.hats"
#include "ui_workspace/render/private/ui_render/callout_style.hats"
#include "ui_workspace/render/private/ui_render/convert_sub.hats"
#include "ui_workspace/render/private/ui_render/draw_leaf_styled.hats"
#include "ui_workspace/render/private/ui_render/caret_follow.hats"
#include "ui_workspace/render/private/ui_render/sel_lines.hats"
#include "ui_workspace/render/private/ui_render/draw_tabrow_impl.hats"
#include "ui_workspace/render/private/ui_render/node_covering_impl.hats"
#include "ui_workspace/render/private/ui_render/link_hit.hats"
#include "ui_workspace/render/private/ui_render/point_hit.hats"
#include "ui_workspace/render/private/ui_render/embed_selection.hats"
#include "ui_workspace/render/private/ui_render/link_peek.hats"
#include "ui_workspace/render/private/ui_render/card_page.hats"
