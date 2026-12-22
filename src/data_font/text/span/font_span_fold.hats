(* The one walk over a layout's parts in visual (order table) order: the part an entry names, a part by its type, is
   handed, with its runs row, to font_span_fold$step. A caller supplies that and, when the walk may stop early,
   font_span_fold$live; fe, re and xe are its font, renderer and plain values
   (FontSpanNone when it has none). *)
datatype FontSpanNone =
    FontSpanNone

datatype FontSpanMore =
      FontSpanGo
    | FontSpanStop

extern fun{a:vt@ype} font_span_fold$live(acc: !a): FontSpanMore

implement{a} font_span_fold$live(acc) = FontSpanGo()

extern fun{a,f,r,x:vt@ype} font_span_fold$step{n,i:nat | i < n}(
    fe: !f,
    re: !r,
    xe: !x,
    runs: !FontSpanRunsOf(n),
    row: int(i),
    part: FontSpanPart,
    acc: a
): a

fun{a,f,r,x:vt@ype} font_span_fold_part{n,i:nat | i < n}(
    fe: !f,
    re: !r,
    xe: !x,
    layout: !FontSpanLayoutOf(n),
    row: int(i),
    acc: a
):<1> a = let
    val+ FontSpanLayout(held, items, runs, rows, unused, count, width, direction) = layout
in
    font_span_fold$step<a,f,r,x>(fe, re, xe, runs, row, font_span_part_at(layout, row), acc)
end

fun{a,f,r,x:vt@ype} font_span_fold_from{m,n,i:nat | i + m <= n; n <= SZ_MAX} .<m>. (
    left: int(m),
    fe: !f,
    re: !r,
    xe: !x,
    layout: !FontSpanLayoutOf(n),
    order: !arrayptr(natLt(n), n),
    index: int(i),
    acc: a
):<1> a =
    if left = 0 then
        acc
    else let
        val row = arrayptr_get_at<natLt(n)>(order, i2sz(index))
        val next = font_span_fold_part<a,f,r,x>(fe, re, xe, layout, row, acc)
    in
        case+ font_span_fold$live<a>(next) of
        | FontSpanGo() =>
            font_span_fold_from<a,f,r,x>(left - 1, fe, re, xe, layout, order, index + 1, next)
        | FontSpanStop() => next
    end

fun{a,f,r,x:vt@ype} font_span_fold{n:nat}(
    fe: !f,
    re: !r,
    xe: !x,
    layout: !FontSpanLayoutOf(n),
    acc: a
):<1> a = let
    val+ FontSpanLayout(held, items, runs, rows, order, n, width, direction) = layout
in
    font_span_fold_from<a,f,r,x>(n, fe, re, xe, layout, order, 0, acc)
end
