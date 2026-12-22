(* The laid-out geometry of a document as the plain numbers the harnesses compare and print: exact
   up to 2^30 pixels, far above every fixture. *)
#ifndef TEST_LAYOUT_PX_HATS
#define TEST_LAYOUT_PX_HATS

staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_layout_cache.sats"
#include "support/test_line_ix.hats"

fun test_line_y{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): WindowH =
    docpx_height(doc_line_top(d, doc_line_ix(d, i)))

fun test_line_step{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): WindowH =
    docpx_height(doc_line_extent(d, doc_line_ix(d, i)))

fun test_node_y{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): WindowH =
    docpx_height(doc_node_top_at(d, i))

fun test_node_height{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): WindowH =
    docpx_height(doc_node_extent_at(d, i))

fun test_layout_height{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): WindowH =
    docpx_height(doc_layout_cache_extent(d))

#endif
