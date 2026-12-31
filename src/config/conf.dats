#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "config/conf.sats"
staload "foundation/pixel.sats"
#include "foundation/doc_pixel_ops.hats"

macdef BUF_SZ_PATH = 256
macdef BUF_SZ_NAME = 64
macdef BUF_SZ_CONTENT = 4096
macdef BUF_SZ_LARGE = 8192
macdef BUF_SZ_PATHS = 1024

macdef KEY_ACTIVE_VAULT = "\"active_vault\""
#define KEY_ACTIVE_VAULT_LEN 14

macdef KEY_PATH = "\"path\""
#define KEY_PATH_LEN 6

macdef KEY_NAME = "\"name\""
#define KEY_NAME_LEN 6

macdef KEY_CONF_DIR = "\"conf_dir\""
#define KEY_CONF_DIR_LEN 10

macdef KEY_SCROLL = "\"scroll\""
#define KEY_SCROLL_LEN 8
macdef KEY_LINE = "\"line\""
#define KEY_LINE_LEN 6

macdef KEY_FONT_PX = "\"font_px\""
#define KEY_FONT_PX_LEN 9

macdef KEY_DOC_FONT_PX = "\"doc_font_px\""
#define KEY_DOC_FONT_PX_LEN 13

macdef KEY_VIEWMODE = "\"viewmode\""
#define KEY_VIEWMODE_LEN 10

macdef KEY_SPLIT = "\"split\""
#define KEY_SPLIT_LEN 7

macdef KEY_ACTIVE = "\"active\""
#define KEY_ACTIVE_LEN 8

macdef KEY_RIGHT_ACTIVE = "\"right_active\""
#define KEY_RIGHT_ACTIVE_LEN 14

macdef KEY_TAB_COUNT = "\"tab_count\""
#define KEY_TAB_COUNT_LEN 11

macdef KEY_PANE = "\"pane\""
#define KEY_PANE_LEN 6

macdef KEY_OPEN_DIRS = "\"open_dirs\""
#define KEY_OPEN_DIRS_LEN 11

macdef KEY_SIDEBAR_OPEN = "\"sidebar_open\""
#define KEY_SIDEBAR_OPEN_LEN 14

macdef KEY_SIDEBAR_WIDTH = "\"sidebar_width\""
#define KEY_SIDEBAR_WIDTH_LEN 15

macdef KEY_TREE_SORT = "\"tree_sort\""
#define KEY_TREE_SORT_LEN 11

macdef CHAR_LBRACE = 123
macdef CHAR_RBRACE = 125

macdef VAULT_META_STRIDE_BYTES = 16
macdef VAULT_META_STRIDE_WORDS = 4
macdef VAULT_META_FIELD_POFF = 0
macdef VAULT_META_FIELD_PLEN = 1
macdef VAULT_META_FIELD_NOFF = 2
macdef VAULT_META_FIELD_NLEN = 3

macdef SESSION_DEFAULT_FONT_PX = 18
macdef SESSION_DEFAULT_DOC_FONT_PX = 18
macdef SESSION_MISSING_SIDEBAR_WIDTH = 240

(* Private implementation groups share this owner and its linear representation. *)
#include "config/private/conf/scan.hats"
#include "config/private/conf/extract_vault_name.hats"
#include "config/private/conf/conf_set_active_vault.hats"
#include "config/private/conf/session_parse.hats"
#include "config/private/conf/prefs_conf.hats"
#include "config/private/conf/keybindings_conf.hats"
