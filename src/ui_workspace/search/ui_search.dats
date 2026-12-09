#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef REFRESH_SEARCH_IXF_INITIAL_BYTES = 64
macdef REFRESH_SEARCH_IXS_INITIAL_BYTES = 64
macdef REFRESH_SEARCH_IXP_INITIAL_BYTES = 64
macdef REFRESH_SEARCH_IXB_INITIAL_BYTES = 64
macdef REFRESH_SEARCH_HJUMP_INITIAL_BYTES = 64

staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/search/ui_search.sats"
staload "airlock.sats"
staload "os/diag.sats"
staload "data_ast/document/doc.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "search/ix_store.sats"
staload "search/ix_fold.sats"
staload "search/ix_query.sats"
staload "search/ix_build.sats"
staload "search/ix_match.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "search/parallel/search_parallel.sats"
staload "core_runtime/workers.sats"

implement search_case_map_path(generated, path) = let
    val () = buffer_append_string(path, generated)
in
    buffer_append_string(path, "/search-case-map.bin")
end

(* hmeta holds n whole rows of SEARCH_RESULT_WORDS = 4 words (16 bytes) within its capacity c, so
   row r < n and its words are proven. The header of the file a row belongs to is the nearest row
   at or above it whose match word is negative; ~1 when there is none. *)
fun hit_head_run{c,k:nat | 16 * (k + 1) <= c; c <= SZ_MAX} .<k>. (
    hmeta: !BufN(c),
    r: int(k)
): [h:int | h >= ~1; h <= k] int(h) =
    if bufn_get32(hmeta, 4 * r) < 0 then
        r
    else if r = 0 then
        ~1
    else
        hit_head_run(hmeta, r - 1)

fun hit_rows{c:nat | c <= SZ_MAX}(hmeta: !BufN(c)): [n:nat | 16 * n <= c] int(n) =
    ndiv_g1int_int1(bufn_len(hmeta), 16)

fun hit_copy_file{c:nat | c <= SZ_MAX}(
    hmeta: !BufN(c),
    hits: !Buf,
    row: int,
    dst: &Buf >> _
): bool = let
    val n = hit_rows(hmeta)
    val r = airlock_int(row)
in
    if r >= 0 then (
        if r < n then let
            val head = hit_head_run(hmeta, r)
        in
            if head >= 0 then let
                val off = bufn_get32(hmeta, 4 * head + 1)
                val len = bufn_get32(hmeta, 4 * head + 2)
                val () = buffer_append_sized(dst, hits, off, len)
            in
                true
            end else
                false
        end else
            false
    ) else
        false
end

(* True when row names a hit whose file header was found and copied into dst; dst is empty otherwise. *)
implement find_hit_file(hmeta, hits, row, dst) = let
    val () = buffer_clear(dst)
    val () = buf_index_var(hmeta)
    val found = hit_copy_file(hmeta, hits, row, dst)
    val () = buf_unindex_var(hmeta)
in
    found
end

implement hit_text(hits, off, n, f, r, x, y, c) =
    if ile(n, 0) then
        0
    else
        font_draw_at(f, r, x, y, hits, off, n, c)
