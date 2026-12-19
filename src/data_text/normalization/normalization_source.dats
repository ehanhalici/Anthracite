#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_source.sats"
staload "data_text/normalization/normalization_errors.sats"

fn source_line{p,e:nat | p <= e; e <= SZ_MAX}(
    source: !Buf,
    p: int(p),
    finish: int(e),
    columns: !DraftColumns
):<1> bool = let
    val start = text_skip_span(source, p, finish)
in
    if start >= finish then
        true
    else if buf_peek(source, start) = CHAR_HASH then
        true
    else
        normalization_source_row(source, start, finish, columns)
end

(* The lines of [p, len) until the first rejected row: the remaining span len - p is the measure. *)
fun lines{len,p:nat | p <= len; len <= SZ_MAX} .<len-p>. (
    len: int(len),
    source: !Buf,
    p: int(p),
    columns: !DraftColumns
):<1> bool =
    if p >= len then
        true
    else let
        val finish = text_line_span(source, p, len)
    in
        if not(source_line(source, p, finish, columns)) then
            false
        else if finish < len then
            lines(len, source, finish + 1, columns)
        else
            true
    end

fn rejected{c,d:nat}(rows: BufN(c), maps: BufN(d)):<1> NormalizationDraftLoad = let
    val () = bufn_free(rows)
    val () = bufn_free(maps)
in
    DraftRejected(NormSource())
end

fn columns_rejected(columns: DraftColumns):<1> NormalizationDraftLoad =
    case+ columns of
    | ~DraftColumns(rows, maps, n, m) => rejected(rows, maps)

(* A source with no row to keep is no draft. *)
fn draft_of(columns: DraftColumns):<1> NormalizationDraftLoad =
    case+ columns of
    | ~DraftColumns(rows, maps, n, m) =>
        if n > 0 then
            DraftLoaded(NormalizationDraft(rows, maps, n, m, false))
        else
            rejected(rows, maps)

implement normalization_source(source) = let
    val columns = DraftColumns(bufn_make(WORD16_MODULUS), bufn_make(WORD16_MODULUS), 0, 0)
in
    if lines(buf_len(source), source, 0, columns) then
        draft_of(columns)
    else
        columns_rejected(columns)
end
