#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef MAKE_EMPTY_TABS_TITLE_INITIAL_BYTES = 16
macdef MAKE_EMPTY_TABS_PATH_INITIAL_BYTES = 4
macdef RESOLVE_VAULT_BUFFER_ACT_INITIAL_BYTES = 256
macdef OPEN_RESOLVE_VAULT_BUFFER_INITIAL_BYTES = 256
macdef OPEN_SCAN_VAULTS_VPATHS_INITIAL_BYTES = 2048
macdef OPEN_SCAN_VAULTS_VNAMES_INITIAL_BYTES = 512
macdef OPEN_SCAN_VAULTS_VMETA_INITIAL_BYTES = 512
macdef APP_RECORD_MAKE_CLIP_INITIAL_BYTES = 64
macdef APP_RECORD_MAKE_PROMPTB_INITIAL_BYTES = 256
macdef APP_RECORD_MAKE_QUERY_INITIAL_BYTES = 64
macdef APP_RECORD_MAKE_TREE_INITIAL_BYTES = 64
macdef APP_RECORD_MAKE_TMETA_INITIAL_BYTES = 64
macdef APP_RECORD_MAKE_TOPEN_INITIAL_BYTES = 64
macdef APP_RECORD_MAKE_HITS_INITIAL_BYTES = 64
macdef APP_RECORD_MAKE_HMETA_INITIAL_BYTES = 64
macdef APP_RECORD_MAKE_IXP_INITIAL_BYTES = 64
macdef APP_RECORD_MAKE_IXQ_INITIAL_BYTES = 64
macdef APP_RECORD_MAKE_HJUMP_INITIAL_BYTES = 64
macdef APP_RECORD_MAKE_SCRATCH_INITIAL_BYTES = 4096
macdef APP_RECORD_MAKE_IMGPATH_INITIAL_BYTES = 64
macdef APP_OPEN_TAB_PANE_INITIAL_BYTES = 16
macdef APP_OPEN_OPEN_DIRS_INITIAL_BYTES = 128
macdef CHECK_ROW_OPEN_TMP_INITIAL_BYTES = 256
macdef DRAW_TREE_ROW_BASE_INITIAL_BYTES = 8
macdef DRAW_CONFIG_FONT_ROW_PBUF_INITIAL_BYTES = 256
macdef DRAW_CONFIG_FONT_ROW_NBUF_INITIAL_BYTES = 64
macdef DRAW_VAULT_ITEM_NBUF_INITIAL_BYTES = 64
macdef DRAW_VAULT_ITEM_PBUF_INITIAL_BYTES = 256
macdef WIKI_TARGET_PREP_REL_INITIAL_BYTES = 8
macdef WIKI_TARGET_PREP_FULL_INITIAL_BYTES = 8
macdef HANDLE_LINK_CLICK_URL_INITIAL_BYTES = 16
macdef APP_WIKI_OPEN_ANCHOR_INITIAL_BYTES = 8
macdef APP_WIKI_OPEN_SHOWN_INITIAL_BYTES = 8
macdef NEW_EMPTY_TAB_BUFFER_INITIAL_BYTES = 4
macdef NEW_EMPTY_TAB_BUFFER_ALTERNATE_INITIAL_BYTES = 16
macdef FILL_NODE_PATH_REL_INITIAL_BYTES = 64
macdef FILL_NODE_PATH_FULL_INITIAL_BYTES = 160
macdef COPY_NODE_HERE_SHOWN_INITIAL_BYTES = 160
macdef OPEN_HIT_HITFILE_INITIAL_BYTES = 16
macdef HANDLE_PROMPT_SUBMISSION_DIR_INITIAL_BYTES = 8
macdef HANDLE_PROMPT_SUBMISSION_CUR_INITIAL_BYTES = 8
macdef SELECT_VAULT_ROW_PBUF_INITIAL_BYTES = 256
macdef TREE_OPEN_FILE_CUR_INITIAL_BYTES = 8
macdef MOVE_DRAGGED_FILE_SRCP_INITIAL_BYTES = 8
macdef MOVE_DRAGGED_FILE_DSTP_INITIAL_BYTES = 8
macdef MOVE_DRAGGED_FILE_NAME_INITIAL_BYTES = 8
macdef MOVE_DRAGGED_FILE_FINAL_INITIAL_BYTES = 8

staload "mem.sats"
#include "mem_array.hats"
staload "foundation/instant.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/work_tally.sats"
staload _ = "foundation/arith.dats"
staload "flag.sats"
staload "os/cstr.sats"
staload "os/path_words.sats"
staload "win/win.sats"
staload "win/input.sats"
staload "win/system_news.sats"
staload "win/touch.sats"
staload "win/text_field.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "foundation/palette.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_anchor.sats"
staload "data_ast/document/doc_geometry.sats"
staload "data_ast/syntax/ast.sats"
staload "data_image/image.sats"
staload "effect/need.sats"
staload "core_runtime/document_log.sats"
staload "core_runtime/work_publish.sats"
staload "core_runtime/workspace_log.sats"
staload "ingress/ingress.sats"
staload "ingress/note_recovery.sats"
staload "os/beside_names.sats"
staload "ui_workspace/application/ui.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
#include "foundation/quotient.hats"
#include "foundation/doc_pixel_ops.hats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/tree/ui_tree_order.sats"
staload "ui_workspace/application/tree_effects.sats"
staload "ingress/watch.sats"
staload "os/changes.sats"
staload "ui_workspace/merge/merge3.sats"
staload "ui_workspace/application/render_effects.sats"
staload "ui_workspace/search/ui_search.sats"
staload "ui_workspace/search/query_box.sats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/commands/ui_menu.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_strip.sats"
staload "ui_workspace/visual/visual_navigation.sats"
staload "ui_workspace/visual/source_navigation.sats"
staload "ui_workspace/visual/visual_query.sats"
staload "ui_workspace/render/ui_render.sats"
staload "ui_workspace/application/work_rate.sats"
staload "ui_workspace/widgets/ui_widgets.sats"
staload "config/conf.sats"
staload "core_runtime/config_io.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "ui_workspace/tabs/ui_tab_history.sats"
staload "search/ix_store.sats"
staload "data_text/utf8/utf8.sats"
staload "search/ix_build.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/text_engine_startup.sats"
staload "core_runtime/font_files.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/text/span/font_span_paint.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/run/font_run.sats"
staload "ui_workspace/state/editor_fsm.sats"

(* Private implementation groups share this owner and its linear representation. *)
#include "ui_workspace/application/private/ui/stored_text.hats"
#include "ui_workspace/application/private/ui/tab_effects.hats"
#include "ui_workspace/application/private/ui/iand.hats"
#include "ui_workspace/application/private/ui/init_vault_tabs.hats"
#include "ui_workspace/application/private/ui/note_open.hats"
#include "ui_workspace/application/private/ui/free_input_bufs.hats"
#include "ui_workspace/application/private/ui/tab_strip_pane.hats"
staload "search/parallel/search_parallel.sats"
staload "ui_workspace/application/search_effects.sats"
staload "core_runtime/workers.sats"
#include "ui_workspace/application/private/ui/search_job.hats"
#include "ui_workspace/application/private/ui/tree_expander_hit.hats"
#include "ui_workspace/application/private/ui/name_lines.hats"
#include "ui_workspace/application/private/ui/tree_rows.hats"
#include "ui_workspace/application/private/ui/pane_header.hats"
#include "ui_workspace/application/private/ui/explorer_header.hats"
#include "ui_workspace/application/private/ui/draw_side_body.hats"
#include "ui_workspace/application/private/ui/narrow.hats"
#include "ui_workspace/application/private/ui/drag_helpers.hats"
#include "ui_workspace/application/private/ui/name_tip.hats"
#include "ui_workspace/application/private/ui/link_peek.hats"
#include "ui_workspace/application/private/ui/merge_dialog.hats"
#include "ui_workspace/application/private/ui/note_cards.hats"
#include "ui_workspace/application/private/ui/merge_events.hats"
#include "ui_workspace/application/private/ui/settings_window.hats"
#include "ui_workspace/application/private/ui/settings_events.hats"
#include "ui_workspace/application/private/ui/vault_dialog.hats"
#include "ui_workspace/application/private/ui/touch_ends.hats"
#include "ui_workspace/application/private/ui/sheet.hats"
#include "ui_workspace/application/private/ui/ensure_index_step.hats"
#include "ui_workspace/application/private/ui/doc_seek_anchor.hats"
#include "ui_workspace/application/private/ui/wiki_open_file.hats"
#include "ui_workspace/application/private/ui/fill_dir_vault_or_cwd.hats"
#include "ui_workspace/application/private/ui/clear_node.hats"
#include "ui_workspace/application/private/ui/tab_cycle_next.hats"
#include "ui_workspace/application/private/ui/vault_dialog_click.hats"
#include "ui_workspace/application/private/ui/topbar_toggle_search.hats"
#include "ui_workspace/application/private/ui/link_peek_events.hats"
#include "ui_workspace/application/private/ui/context_menu_actions.hats"
#include "ui_workspace/application/private/ui/down_menu_clip.hats"
#include "ui_workspace/application/private/ui/narrow_press.hats"
#include "ui_workspace/application/private/ui/open_general_context.hats"
#include "ui_workspace/application/private/ui/pane_start_x.hats"
#include "ui_workspace/application/private/ui/text_field.hats"
#include "ui_workspace/application/private/ui/system_news.hats"
#include "ui_workspace/application/private/ui/on_up_drop.hats"
#include "ui_workspace/application/private/ui/touch_events.hats"
#include "ui_workspace/application/private/ui/back.hats"
#include "ui_workspace/application/private/ui/event_route.hats"
#include "ui_workspace/application/private/ui/selftest_gutter_arrow.hats"
#include "ui_workspace/application/private/ui/selftest_embed_navigation.hats"
#include "ui_workspace/application/private/ui/selftest_app.hats"
#include "ui_workspace/application/private/ui/selftest_search_jobs.hats"
#include "ui_workspace/application/private/ui/selftest_link_untold.hats"
#include "ui_workspace/application/private/ui/selftest_sidebar_scroll.hats"
#include "ui_workspace/application/private/ui/selftest_name_tip.hats"
#include "ui_workspace/application/private/ui/selftest_touch_menu.hats"
#include "ui_workspace/application/private/ui/selftest_vault_switch.hats"
#include "ui_workspace/application/private/ui/selftest_open_in_place.hats"
#include "ui_workspace/application/private/ui/selftest_own_write.hats"
#include "ui_workspace/application/private/ui/selftest_tab_close.hats"
#include "ui_workspace/application/private/ui/selftest_link_peek.hats"
#include "ui_workspace/application/private/ui/selftest_reading_click.hats"
#include "ui_workspace/application/private/ui/selftest_dialog_fit.hats"
#include "ui_workspace/application/private/ui/selftest_narrow.hats"
#include "ui_workspace/application/private/ui/selftest_answer_hold.hats"
#include "ui_workspace/application/private/ui/selftest_session_place.hats"
#include "ui_workspace/application/private/ui/selftest_sheet.hats"
#include "ui_workspace/application/private/ui/selftest_session_roundtrip.hats"
