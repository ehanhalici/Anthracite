#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "text/normalization/normalization_contracts.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_source.sats"
staload "data_text/normalization/normalization_graph.sats"
staload "data_text/normalization/normalization_graph_build.sats"

fun append_checked(b: &Buf >> Buf, value: string, size: int): void = let
    val n = airlock_int(size)
in
    if n >= 0 then
        buf_append(b, c_str_ptr(value), n)
    else let
        val () = println!("event=test_fixture status=rejected reason=negative_length")
    in
        anth_die_void()
    end
end

fun bytes(value: string): Buf = let
    val size = c_strlen(value)
    var result = buf_make(airlock_int(size + 1))
    val () = append_checked(result, value, size)
in
    result
end

fun rejected(value: string): Nat = let
    val source = bytes(value)
    val result = normalization_source(source)
    val () = buf_free(source)
in
    case+ result of
    | ~DraftRejected(error) => 0
    | ~DraftLoaded(draft) => let
            val () = normalization_draft_dispose(draft)
        in
            1
        end
end

fun cycle(): Nat = let
    val source = bytes("0041;A;Lu;0;L;0042;;;;N;;;;;\n0042;B;Lu;0;L;0041;;;;N;;;;;\n")
    val result = normalization_source(source)
    val () = buf_free(source)
in
    case+ result of
    | ~DraftRejected(error) => 1
    | ~DraftLoaded(draft) => let
            val acyclic = normalization_draft_graph(draft)
            val () = normalization_draft_dispose(draft)
        in
            if acyclic then 1 else 0
        end
end

fun expansion_chain(): Nat = let
    val source = bytes(
        "0041;A;Lu;0;L;0042 0042;;;;N;;;;;\n0042;B;Lu;0;L;0043 0043;;;;N;;;;;\n0300;MARK;Mn;230;NSM;;;;;N;;;;;\n"
    )
    val result = normalization_source(source)
    val () = buf_free(source)
in
    case+ result of
    | ~DraftRejected(error) => 1
    | ~DraftLoaded(draft) => let
            val valid = normalization_draft_graph(draft)
            val first = normalization_draft_row(draft, 0)
            val correct = valid andalso ieq(first.canonical, 4) andalso ieq(first.compatibility, 4)
            val () = normalization_draft_dispose(draft)
        in
            if correct then 0 else 1
        end
end

fun doubling_rows{c,m:nat | c <= SZ_MAX}{n,i:nat | 36 * (i + n) <= c; 8 * (i + n) <= m} .<n>. (
    n: int(n),
    rows: !BufN(c),
    maps: !BufN(m),
    i: int(i)
): void =
    if n = 0 then
        ()
    else let
        val cp = (256 + i)
        val at = i + i
        val row = @{
            cp = cp,
            ccc = 0,
            kind = CanonicalMapping(),
            offset = at,
            count = 2,
            depth = 0,
            canonical = 0,
            compatibility = 0,
            excluded = false
        }
        val () = normalization_row_write(rows, 9 * i, row)
        val () = bufn_set32(maps, 2 * i, (cp + 1))
        val () = bufn_set32(maps, 2 * i + 1, (cp + 1))
    in
        doubling_rows(n - 1, rows, maps, i + 1)
    end

fun fill_rows{c,m:nat}(rows: !BufN(c), maps: !BufN(m)): void =
    if bufn_capacity(rows) >= 36 * 31 then (
        if bufn_capacity(maps) >= 8 * 31 then
            doubling_rows(31, rows, maps, 0)
        else
            ()
    ) else
        ()

fun expansion_overflow(): Nat = let
    val rows = bufn_make(1116)
    val maps = bufn_make(248)
    val () = fill_rows(rows, maps)
    val draft = NormalizationDraft(rows, maps, 31, 62, false)
    val accepted = normalization_draft_graph(draft)
    val () = normalization_draft_dispose(draft)
in
    if accepted then 1 else 0
end

implement normalization_source_contracts() =
    rejected("0041;A;Lu;999;L;0042;;;;N;;;;;\n")
        + rejected("0041;A;Lu;0;L;<unknown> 0042;;;;N;;;;;\n")
        + rejected("0041;A;Lu;0;L;<font> D800;;;;N;;;;;\n")
        + rejected("0041;A;Lu;0;L;ZZZZ;;;;N;;;;;\n")
        + rejected("AC00;HANGUL;Lo;0;L;0042;;;;N;;;;;\n")
        + cycle()
        + expansion_chain()
        + expansion_overflow()
