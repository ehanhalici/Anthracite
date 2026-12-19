#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"

(* A running maximum of component counts, a uint16 each: a rule's count replaces it only when
   strictly larger. *)
fn grown{m,v:nat | m <= 65535; v <= 65535}(
    maximum: int(m),
    value: int(v)
):<> [r:nat | r <= 65535] int(r) = if value > maximum then value else maximum

fun rules{nb,n,i,m:nat | i + n <= 65535; m <= 65535} .<n>. (
    left: int(n),
    b: !BufN(nb),
    s: OtSpan,
    i: int(i),
    maximum: int(m)
):<1> [r:nat | r <= 65535] int(r) =
    if left = 0 then
        maximum
    else let
        val child = gsub_ligature_rule_in(b, s, i)
    in
        rules(left - 1, b, s, i + 1, grown(maximum, gsub_ligature_rule_size_in(b, child)))
    end

fun sets{nb,n,i,im,c,m:nat | im <= nb; i + n == c; m <= 65535} .<n>. (
    left: int(n),
    b: !BufN(nb),
    info: GsubLigatureInfoAt(im, c),
    i: int(i),
    maximum: int(m)
):<1> [r:nat | r <= 65535] int(r) =
    if left = 0 then
        maximum
    else let
        val child = gsub_ligature_set_at(b, info, i)
        val count = gsub_ligature_set_count_in(b, child)
    in
        sets(left - 1, b, info, i + 1, rules(count, b, child.span, 0, maximum))
    end

(* The set count is a size of the image (at most SZ_MAX bytes), the one fact the walk needs. *)
implement gsub_ligature_maximum_in{n,m}(b, info) = let
    val capacity = bufn_capacity(b)
in
    sets(info.count, b, info, 0, 0)
end
