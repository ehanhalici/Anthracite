(* How the objects of Direct3D begin and end (gfx_dx/dx_object.sats, gfx_dx/d3d11_c.sats). As it stands this file is
   accepted: a ring is made, opened, written, closed, drawn from and released. With one step left out, twice, or too
   early it is not. The cases are the names given to patsopt with -DATS (expect_object_ends.cmake). *)
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "gfx_dx/dx_object.sats"
staload "gfx_dx/dx_numbers.sats"
staload "gfx_dx/d3d11_c.sats"
staload "gfx_dx/dx_device.sats"

(* Three vertices at the start of the ring, and a triangle of them. *)
fn triangle(context: !Com(DkContext), ring: !Com(DkRing), vertices: ptr):<1> void = let
    var mapped: Mapped(null)?
    prval open_pf = unit_v()
    val r = ring_open(open_pf | context, ring, 0u, MAP_FRESH, 0u, mapped)
in
    if r >= 0 then let
        prval Some_v(open_pf) = open_pf
        prval () = opt_unsome(mapped)
#if defined(WRITTEN_TOO_FAR)
#then
        val _ = vertices_written{..}{RING_VERTICES,3}(
            open_pf | ptr_add<byte>(mapped.pData, VERTEX_BYTES * RING_VERTICES),
            vertices,
            i2sz(VERTEX_BYTES * 3)
        )
#else
#endif
        val _ = vertices_written{..}{0,3}(open_pf | mapped.pData, vertices, i2sz(VERTEX_BYTES * 3))
#if defined(LEFT_OPEN)
#then
#else
        val () = ring_close(open_pf | context, ring, 0u)
#endif
#if defined(WRITTEN_CLOSED)
#then
        val _ = vertices_written{..}{0,3}(open_pf | mapped.pData, vertices, i2sz(VERTEX_BYTES * 3))
#else
#endif
#if defined(DRAWN_TOO_FAR)
#then
        val () = ID3D11DeviceContext_Draw(context, 3u, 32766u)
#else
#endif
    in
        ID3D11DeviceContext_Draw(context, 3u, 0u)
    end else let
        prval None_v() = open_pf
        prval () = opt_unnone(mapped)
    in
    end
end

(* The constants of a program that reads four floats. *)
fn told(context: !Com(DkContext), to: !Com(DkConstants(4))):<1> void = let
#if defined(CONSTANTS_OF_ANOTHER)
#then
    var constants = @[float][12] (0.0f)
#else
    var constants = @[float][4] (0.0f)
#endif
in
    constants_sent(context, to, 0u, the_null_ptr, constants, 0u, 0u)
end

fn drawn(
    device: !Com(DkDevice),
    context: !Com(DkContext),
    desc: &BufferDesc(RING_BYTES),
    vertices: ptr
):<1> void = let
    var ring: Com(DkRing)?
    val r = ring_create(device, desc, the_null_ptr, ring)
#if defined(ANSWER_NOT_READ)
#then
    prval () = opt_unsome(ring)
    val () = triangle(context, ring, vertices)
    val () = dx_release(ring)
#else
    val () =
        if r >= 0 then let
            prval () = opt_unsome(ring)
            val () = triangle(context, ring, vertices)
#if defined(NEVER_RELEASED)
#then
#else
            val () = dx_release(ring)
#endif
#if defined(RELEASED_TWICE)
#then
            val () = dx_release(ring)
#else
#endif
#if defined(USED_AFTER)
#then
            val () = triangle(context, ring, vertices)
#else
#endif
        in
        end else let
            prval () = opt_unnone(ring)
        in
        end
#endif
in
end
