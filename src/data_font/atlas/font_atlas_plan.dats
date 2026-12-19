#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_atlas.sats"

(* Where the box goes before the atlas is known to have room below: right of the pen, or at the
   start of the next row when it does not fit the row. *)
typedef FontAtlasSpot(w:int) = [x,y,r:nat | x + w + 2 <= 1023; y <= 1279; r <= 254] @{
    x = int(x),
    y = int(y),
    row = int(r)
}

fn font_atlas_spot{w:nat | w <= 254}(f: !Font, bw: int(w)):<1> FontAtlasSpot(w) = let
    val px = font_get_pen_x(f)
    and py = font_get_pen_y(f)
    and row = font_get_row_h(f)
in
    if px + bw + 2 >= font_atlas_w(f) then
        @{x = 2, y = py + row + 2, row = 0}
    else
        @{x = px, y = py, row = row}
end

(* The height of a row that holds a box of height a: the taller of the two. *)
fn font_atlas_taller{a,b:nat | a <= 254; b <= 254}(
    a: int(a),
    b: int(b)
):<> [m:nat | m <= 254] int(m) = if a > b then a else b

(* The box goes right of the pen, or to the start of the next row when it does not fit the row, or to
   the origin when it does not fit the atlas. The pen, the row and the atlas side are the facts of
   their types, so the slot proves the box and its margin inside the atlas. *)
implement font_atlas_plan{w,h}(f, bw, bh) = let
    val spot = font_atlas_spot(f, bw)
    val tall = font_atlas_taller(bh, spot.row)
in
    if spot.y + bh + 2 >= font_atlas_h(f) then
        @{x = 2, y = 2, row = bh, reset = true}
    else
        @{x = spot.x, y = spot.y, row = tall, reset = false}
end
