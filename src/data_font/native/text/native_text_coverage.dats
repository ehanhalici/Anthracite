#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_font/native/text/native_text_coverage.sats"

(* The scalars [last - left, last) are covered: left counts down, so the scalar read is last - left. *)
fun covered{nb:nat}{im:nat | im <= nb}{k,n,f:nat | n <= f; f <= k} .<n>. (
    left: int(n),
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfoOf(im),
    ignorable: !PropertyMap(8),
    source: !ScalarTextOf(k),
    last: int(f)
):<1> bool =
    if left = 0 then
        true
    else let
        val cp = scalar_value_at(source, last - left)
        val supported =
            ine(property_value(ignorable, cp), 0) orelse igt(sfnt_map_direct(dir, cp), 0)
    in
        supported andalso covered(left - 1, dir, b, info, ignorable, source, last)
    end

(* The cmap of a face is read over an image indexed by the caller, the face bound to it by one comparison. *)
fn covered_bound{nb:nat}{k,n,f:nat | n <= f; f <= k}(
    left: int(n),
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfo,
    ignorable: !PropertyMap(8),
    source: !ScalarTextOf(k),
    last: int(f)
):<1> bool = let
    val bound = sfnt_info_bind(info, bufn_len(b))
in
    covered(left, dir, b, bound, ignorable, source, last)
end

(* The same for a caller that holds two unindexed faces (the candidate selection): one borrow per face. *)
fn covered_in{k,n,f:nat | n <= f; f <= k}(
    left: int(n),
    b: !Buf,
    info: SfntInfo,
    ignorable: !PropertyMap(8),
    source: !ScalarTextOf(k),
    last: int(f)
):<1> bool = let
    val dir = sfnt_charmap_make()
    val () = sfnt_direct_fill_buf(dir, b, info)
    val () = buf_index_borrow(b)
    val r = covered_bound(left, dir, b, info, ignorable, source, last)
    val () = buf_unindex_borrow(b)
    val () = sfnt_charmap_free(dir)
in
    r
end

(* A range that is inverted or does not lie inside the scalars names no scalars of the text: it is covered by no
   face (an item always ends past its start). *)
implement native_text_range_covered_in(dir, b, info, ignorable, source, start, finish) = let
    val s = airlock_int(start)
    val f = airlock_int(finish)
in
    if s < 0 then
        false
    else if f < s then
        false
    else if f > scalar_count(source) then
        false
    else
        covered_bound(f - s, dir, b, info, ignorable, source, f)
end

implement native_text_cluster_face(
    preferred,
    pinfo,
    alternative,
    ainfo,
    ignorable,
    source,
    start,
    finish
) = let
    val s = airlock_int(start)
    val f = airlock_int(finish)
in
    if s < 0 then
        ClusterMissing()
    else if f < s then
        ClusterMissing()
    else if f > scalar_count(source) then
        ClusterMissing()
    else if covered_in(f - s, preferred, pinfo, ignorable, source, f) then
        ClusterPreferred()
    else if covered_in(f - s, alternative, ainfo, ignorable, source, f) then
        ClusterAlternative()
    else
        ClusterMissing()
end
