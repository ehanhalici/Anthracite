#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef TEST_TURKISH_FOLD_BUFFER_INITIAL_BYTES = 16
macdef TEST_QUERY_PARSE_BUFFER_INITIAL_BYTES = 32
macdef TEST_QUERY_PARSE_POOL_INITIAL_BYTES = 32
macdef TEST_QUERY_PARSE_TERMS_INITIAL_BYTES = 32
macdef TEST_BLOOM_TRIGRAM_IXB_INITIAL_BYTES = 256
macdef TEST_DOC_FIND_AND_REVEAL_BUFFER_INITIAL_BYTES = 16
macdef SETUP_TEST_INDEX_BODY_INITIAL_BYTES = 128
macdef TEST_SEARCH_MATCH_PATH_INITIAL_BYTES = 32
macdef TEST_SEARCH_MATCH_IXF_INITIAL_BYTES = 64
macdef TEST_SEARCH_MATCH_IXS_INITIAL_BYTES = 64
macdef TEST_SEARCH_MATCH_IXP_INITIAL_BYTES = 64
macdef TEST_SEARCH_MATCH_IXB_INITIAL_BYTES = 256
macdef TEST_SEARCH_MATCH_HITS_INITIAL_BYTES = 64
macdef TEST_SEARCH_MATCH_HMETA_INITIAL_BYTES = 64
macdef TEST_SEARCH_MATCH_HJUMP_INITIAL_BYTES = 64
macdef TEST_SEARCH_MATCH_BUFFER_INITIAL_BYTES = 16
macdef TEST_SEARCH_MATCH_VAULT_INITIAL_BYTES = 4

staload "mem.sats"
staload "foundation/arith.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "os/selftest_fixture.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "search/ix_store.sats"
staload "search/ix_fold.sats"
staload "search/ix_query.sats"
staload "search/ix_build.sats"
staload "search/ix_match.sats"
staload "search/ix_test.sats"

fun test_turkish_fold(): bool = let
    var b1 = buf_make(TEST_TURKISH_FOLD_BUFFER_INITIAL_BYTES)
    val () = buffer_append_string(b1, "İSTANBUL")
    var b2 = buf_make(TEST_TURKISH_FOLD_BUFFER_INITIAL_BYTES)
    val () = buffer_append_string(b2, "ıstanbul")
    var f1 = buf_make(TEST_TURKISH_FOLD_BUFFER_INITIAL_BYTES)
    var o1 = buf_make(TEST_TURKISH_FOLD_BUFFER_INITIAL_BYTES)
    val () = fold_whole_buf(b1, f1, o1)
    var f2 = buf_make(TEST_TURKISH_FOLD_BUFFER_INITIAL_BYTES)
    var o2 = buf_make(TEST_TURKISH_FOLD_BUFFER_INITIAL_BYTES)
    val () = fold_whole_buf(b2, f2, o2)
    val eq = buffer_equal_from(f1, f2, 0)
    val () = buf_free(b1);
    val () = buf_free(b2)
    val () = buf_free(f1);
    val () = buf_free(o1)
    val () = buf_free(f2);
    val () = buf_free(o2)
in
    eq
end

(* Operators of the first two terms: words 0 and 4 (the terms hold 4 words each; two terms
   fill 32 bytes, so reserving the 20 bytes read grows nothing when the parse found them). *)
fun first_two_ops{c:nat}(terms: &BufN(c) >> BufN(m)): #[m:nat] bool = let
    val () = bufn_reserve(terms, 20)
    val op0 = bufn_get32(terms, 0)
    val op1 = bufn_get32(terms, 4)
in
    ieq(op0, 1) andalso ieq(op1, 2)
end

fun test_query_parse(): bool = let
    var q = buf_make(TEST_QUERY_PARSE_BUFFER_INITIAL_BYTES)
    val () = buffer_append_string(q, "#tag [[target")
    var pool = buf_make(TEST_QUERY_PARSE_POOL_INITIAL_BYTES)
    var terms = buf_make(TEST_QUERY_PARSE_TERMS_INITIAL_BYTES)
    val n = ix_query_parse(q, pool, terms)
    val () = buf_index_var(terms)
    val ops = first_two_ops(terms)
    val () = buf_unindex_var(terms)
    val ok = ieq(n, 2) andalso ops
    val () = buf_free(q)
    val () = buf_free(pool)
    val () = buf_free(terms)
in
    ok
end

fun test_bloom_trigram(): bool = let
    var ixb = buf_make(TEST_BLOOM_TRIGRAM_IXB_INITIAL_BYTES)
    val () = ix_bloom_ensure(ixb, 1)
    val stored = ix_bloom_set_trigram(ixb, 0, 97, 110, 116)
    val hit = ix_bloom_test_trigram(ixb, 0, 97, 110, 116)
    val miss = ix_bloom_test_trigram(ixb, 0, 120, 121, 122)
    val ok1 = stored andalso hit
    val ok2 = not(miss)
    val () = buf_free(ixb)
in
    ok1 andalso ok2
end

(* 1 collapsed, 0 open, ~1 when the node i is not in the document. *)
fun collapsed_state{n,t:nat}(d: !DocOf(n, t), i: int): [r:int | ~1 <= r; r <= 1] int(r) =
    case+ node_ix(doc_node_count(d), i) of
    | @{found = false, at = _} => ~1
    | @{found = true, at = k} =>
        if is_on(doc_node_collapsed_at(d, k)) then
            1
        else
            0

fun test_doc_find_and_reveal(): bool = let
    var doc: Doc = doc_open()
    val text = "## Baslik\nGizli metin burada\n"
    val () = doc_insert(doc, c_str_ptr(text), c_strlen(text))
    val () = doc_toggle(doc, 0)
    val c1 = ieq(collapsed_state(doc, 0), 1)
    val () = doc_reveal(doc, 15)
    val c2 = ieq(collapsed_state(doc, 0), 0)
    var q = buf_make(TEST_DOC_FIND_AND_REVEAL_BUFFER_INITIAL_BYTES)
    val () = buffer_append_string(q, "burada")
    val p = ix_doc_find(doc, q, 0, 1)
    val past = ix_doc_find(doc, q, 10000, 1)
    val below = ix_doc_find(doc, q, ~5, ~1)
    val back = ix_doc_find(doc, q, 10000, ~1)
    val () = buf_free(q)
    val () = doc_free(doc)
in
    c1
        andalso c2
        andalso igt(p, 0)
        andalso ieq(past, ~1)
        andalso ieq(below, ~1)
        andalso ige(back, 0)
end

implement ix_test_index(path, text, ixf, ixs, ixp, ixb) = let
    val poff = buf_len(ixp)
    val plen = buf_len(path)
    val () = buffer_append_range(ixp, path, 0, plen)
    val fid = ix_file_add(ixf, poff, plen, 0, 0, 0, 0, 0, 0)
    val () = ix_bloom_ensure(ixb, 1)
    var doc: Doc = doc_open()
    val () = doc_insert(doc, c_str_ptr(text), c_strlen(text))
    val () = ix_extract_doc(doc, fid, ixs, ixp, ixb)
in
    doc_free(doc)
end

implement ix_selftest() =
    if test_turkish_fold()
        andalso test_query_parse()
        andalso test_bloom_trigram()
        andalso test_doc_find_and_reveal()
    then
        1
    else
        0
