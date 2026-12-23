(* The decoded outline of a glyph, in the record format of the outline goldens: the contour ends and
   the points with the curve kind. *)
fun print_ends{i,r:nat | i + r <= CONTOUR_CAP} .<r>. (left: int(r), f: !Font, i: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = print!(" ", end_get(f, i))
    in
        print_ends(left - 1, f, i + 1)
    end

(* The curve kind as FreeType tags it: both control points of a cubic are 2. *)
fun curve_tag(on: PointFlag): int = if on = 3 then 2 else on

fun print_points{i,r:nat | i + r <= POINT_LIMIT} .<r>. (left: int(r), f: !Font, i: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = print!(" ", pt_x(f, i), ",", pt_y(f, i), ",", curve_tag(pt_on(f, i)))
    in
        print_points(left - 1, f, i + 1)
    end
