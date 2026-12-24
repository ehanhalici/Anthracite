(* The lists and the digests of cpu_list.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_place.sats"
staload "gfx_cpu/cpu_round.sats"
staload "gfx_cpu/cpu_textures.sats"
staload "gfx_cpu/cpu_bands.sats"
staload _ = "gfx_cpu/cpu_bands.dats"
staload "gfx_cpu/cpu_list.sats"

macdef LIST_ROOM = 256

implement{a} listed_make() = LISTED(0, 0, mem_array_make_list_vt<a>(0, list_vt_nil()))

implement{a} listed_free(all) = let
    val+ ~LISTED(_, room, held) = all
in
    mem_array_free<a>(held, i2sz(room))
end

(* A full list doubles; one that fills the most memory a program asks for ends the program there, as
   every other list does (mem_array_admit). *)
implement{a} listed_add{n}(all, x) = let
    val+ @LISTED(n, room, held) = all
    val k = n
    val had = room
in
    if k < had then let
        val () = arrayptr_set_at_gint<a>(held, k, x)
        val () = n := k + 1
        prval () = fold@(all)
    in
    end else let
        val wider = max(LIST_ROOM, had + had)
        val () = mem_array_admit(i2sz(wider))
        val () = held := mem_array_grow<a>(held, i2sz(had), i2sz(wider), x)
        val () = room := wider
        val () = n := k + 1
        prval () = fold@(all)
    in
    end
end

implement{} listed_count(all) = let
    val+ LISTED(n, _, _) = all
in
    n
end

implement{a} listed_at(all, i) = let
    val+ LISTED(_, _, held) = all
in
    arrayptr_get_at_gint<a>(held, i)
end

implement{a} listed_empty(all) = let
    val+ @LISTED(n, _, _) = all
    val () = n := 0
in
    fold@(all)
end

(* ---- Digests ---- *)

implement piece_fill(box, color) =
    @{
        kind = PieceFill(),
        box = box,
        color = color,
        texture = TEX_NONE,
        place = 0,
        across = @{at = 0.0, step = 0.0},
        down = @{at = 0.0, step = 0.0},
        lower = 0u
    }

implement piece_radius(p) = max(1, min(p.place, PX_MAX_VALUE))

fn kind_code(k: PieceKind):<> uint =
    case+ k of
    | PieceFill() => 1u
    | PieceGradient() => 2u
    | PieceCover() => 3u
    | PiecePicture() => 4u
    | PieceRound() => 5u
    | PieceCapture() => 6u
    | PieceBlur() => 7u

fn two(a: uint, b: uint):<> ullint =
    (g0uint2uint_uint_ullint(a) << 32) lor g0uint2uint_uint_ullint(b)

fn two_ints{a,b:int}(a: int(a), b: int(b)):<> ullint =
    two(g0int2uint_int_uint(a), g0int2uint_int_uint(b))

fn digest_with_box(d: Digest, b: PixelBox):<> Digest =
    digest_with(digest_with(d, two_ints(b.x0, b.x1)), two_ints(b.y0, b.y1))

(* A place or a step of a walk is below 2^25: with 32 bits of its fraction it is a whole number of 64
   bits, and what is dropped is less than any pixel shows. *)
macdef FRACTION = 4294967296.0

fn digest_with_double(d: Digest, v: double):<> Digest =
    digest_with(d, g0int2uint_llint_ullint(g0float2int_double_llint(v * FRACTION)))

fn digest_with_walk(d: Digest, k: Walk):<> Digest =
    digest_with_double(digest_with_double(d, k.at), k.step)

implement piece_digest(p, source) = let
    val d = digest_with_box(two(kind_code(p.kind), p.color), p.box)
in
    case+ p.kind of
    | PieceFill() => d
    | PieceGradient() => digest_with_uint(digest_with_walk(d, p.down), p.lower)
    | PieceCover() => digest_with(digest_with_walk(digest_with_walk(d, p.across), p.down), source)
    | PiecePicture() => digest_with(digest_with_walk(digest_with_walk(d, p.across), p.down), source)
    | PieceRound() => digest_with(d, source)
    | PieceCapture() => d
    | PieceBlur() => digest_with(digest_with_int(d, p.place), source)
end

implement shape_digest(s) = let
    val d = two(s.top, s.bottom)
    val d = digest_with(d, two_ints(s.x, s.y))
    val d = digest_with(d, two_ints(s.w, s.h))
    val d = digest_with(d, two_ints(s.top_left, s.top_right))
    val d = digest_with(d, two_ints(s.bottom_right, s.bottom_left))
    val d = digest_with(d, two(g0int2uint_int_uint(s.border), s.border_color))
in
    digest_with_int(d, s.softness)
end
