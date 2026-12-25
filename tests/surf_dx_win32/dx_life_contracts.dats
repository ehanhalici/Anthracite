(* The runner of tests/surf_dx_win32/verify_dx_window.py for what it cannot see from outside: what the frames, the sizes and
   the textures of Direct3D leave behind, and what the program does when a frame is not shown.

   usage: dx_life_contracts <life | long | occluded | failed | lost> *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "flag.sats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/win.sats"
staload "win_win32/w32_surface.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "gfx_dx/dx_device.sats"
staload "surf_dx_win32/surf_state.sats"
staload "surf_dx_win32/object_airlock.sats"
staload "gfx_dx/dx_header_airlock.sats"
staload "win_win32/window_c.sats"
staload "win_win32/gui_airlock.sats"
#include "support/test_window.hats"

(* ---- Frames ---- *)

fn frame_of(p: !Plat, r: !Rend, w: PxPos, h: PxPos, shade: Nat): void = let
    val () = rend_begin(r, w, h)
    val color = (g0int2uint_int_uint(g0int_mod_int(shade, 200)) << 8) lor 0xFFu
    val () = rend_rect(r, 0, 0, w, h, color)
    val () = rend_rrect(r, 20, 20, 200, 100, 12, 0x3366CCFFu)
    val () = rend_capture(r)
    val () = rend_blur_rect(r, 30, 30, 100, 50, 4)
    val () = rend_flush(r)
in
    test_presented(r, p)
end

fun frames{k:nat} .<k>. (p: !Plat, r: !Rend, left: int(k)): void =
    if left > 0 then let
        val () = frame_of(p, r, 1100, 720, left)
    in
        frames(p, r, left - 1)
    end else
        ()

(* Each frame has another size than the one before. *)
fun sizes{k:nat | k <= 200} .<k>. (p: !Plat, r: !Rend, left: int(k)): void =
    if left > 0 then let
        val () = frame_of(p, r, 700 + 3 * left, 500 + left, left)
    in
        sizes(p, r, left - 1)
    end else
        ()

(* A texture that is made, written, drawn and freed. *)
fn texture_used(p: !Plat, r: !Rend): void = let
    val tex = rend_tex_r8(r, 256, 256)
    val texels = bufn_make(4096)
    prval pf = mul_make{63,64}()
    val () = rend_tex_sub_r8(pf | r, tex, 8, 8, 64, 64, texels, 64, 0)
    val () = bufn_free(texels)
    val () = rend_begin(r, 1100, 720)
    val () = rend_quad(r, tex, ShadeAlpha(), 10, 10, 200, 200, 0.0, 0.0, 1.0, 1.0, 0xFFFFFFFFu)
    val () = rend_flush(r)
    val () = test_presented(r, p)
in
    rend_tex_free(r, tex)
end

fun textures{k:nat} .<k>. (p: !Plat, r: !Rend, left: int(k)): void =
    if left > 0 then let
        val () = texture_used(p, r)
    in
        textures(p, r, left - 1)
    end else
        ()

(* ---- What there is ---- *)

(* The device and the chain of the window; null when it has none. *)
typedef Addresses = @{
    device = ptr,
    chain = ptr
}

fn addresses(p: !Plat): Addresses = let
    val surface = w32_surface_exchange(p, DX_SURFACE_BARE())
    var device: ptr = the_null_ptr
    var chain: ptr = the_null_ptr
    val () =
        case+ surface of
        | DX_SURFACE_BARE() => ()
        | DX_SURFACE_GONE(_) => ()
        | @DX_SURFACE(d, _, c, _, _) => let
                val _ = device_address(device, d, sizeof<ptr>)
                val _ = chain_address(chain, c, sizeof<ptr>)
            in
                fold@(surface)
            end
    val bare = w32_surface_exchange(p, surface)
    val () = surface_close(w32_window(p), bare)
in
    @{device = device, chain = chain}
end

fn references(device: ptr): uint = let
    val _ = reference_added(device)
in
    reference_dropped(device)
end

(* The place a new handle gets in the table of the process: it grows when handles are left behind. *)
fn handle_next(): ullint = let
    val event = CreateEventW(the_null_ptr, 1, 0, the_null_ptr)
    var word: PointerWord
    val () = word.Alignment := 0ull
    val () = word.Buffer := event
    val _ = CloseHandle(event)
in
    word.Alignment
end

fn told(p: !Plat, what: string): void = let
    var memory: CommittedBytes
    val bytes = g0uint2uint_size_uint(sizeof<CommittedBytes>)
    val _ = memory_counters(GetCurrentProcess(), memory, bytes)
    val kib = memory.PagefileUsage / 1024ull
    val n = references((addresses(p)).device)
    val () = println!("when=", what, " references=", n, " handle=", handle_next(), " kib=", kib)
in
    fileref_flush(stdout_ref)
end

fun rounds{k:nat} .<k>. (p: !Plat, r: !Rend, left: int(k)): void =
    if left > 0 then let
        val () = frames(p, r, 1000)
        val () = told(p, "frames")
        val () = sizes(p, r, 200)
        val () = frames(p, r, 100)
        val () = told(p, "sizes")
        val () = textures(p, r, 500)
        val () = frames(p, r, 100)
        val () = told(p, "textures")
    in
        rounds(p, r, left - 1)
    end else
        ()

(* So many rounds of a thousand frames, two hundred sizes and five hundred textures, after some of each: what a round
   leaves behind is what every one does. The device is held until the window is closed, and nobody else has it then. *)
fn life{k:nat}(p: Plat, r: Rend, k: int(k)): int = let
    val () = frames(p, r, 100)
    val () = sizes(p, r, 200)
    val () = textures(p, r, 100)
    val () = frames(p, r, 100)
    val () = told(p, "before")
    val () = rounds(p, r, k)
    val device = (addresses(p)).device
    val _ = reference_added(device)
    val () = test_window_close(p, r)
    val left = reference_dropped(device)
    val () = println!("left=", left, " live=", mem_live())
in
    0
end

(* ---- A frame that is not shown ---- *)

extern fun present_occluded(chain: ptr, interval: uint, flags: uint): int = "sta#%"

extern fun present_failed(chain: ptr, interval: uint, flags: uint): int = "sta#%"

extern fun present_lost(chain: ptr, interval: uint, flags: uint): int = "sta#%"

implement present_occluded(chain, interval, flags) = HEADER_OCCLUDED

implement present_failed(chain, interval, flags) = HEADER_INVALID_CALL

implement present_lost(chain, interval, flags) = HEADER_DEVICE_REMOVED

(* Room for a whole table: a chain that is let go of asks one of the driver's own calls behind those of the header to
   take it down. *)
#define TABLE_BYTES 512

(* The frames of a chain whose Present is another one, and how long they take. The chain gets its own table back, unless
   the window has another by then: that one's table is its own. *)
fn unseen_frames(p: !Plat, r: !Rend, present: PresentCall): void = let
    val chain = (addresses(p)).chain
    var own: ptr
    val _ = address_read(own, chain, sizeof<ptr>)
    val table = bufn_make(TABLE_BYTES)
    val _ = table_read(bufn_ptr(table), own, i2sz(TABLE_BYTES))
    var calls: ChainCalls
    val _ = calls_read(calls, own, sizeof<ChainCalls>)
    val () = calls.Present := present
    val _ = calls_written(bufn_ptr(table), calls, sizeof<ChainCalls>)
    var other: ptr = bufn_ptr(table)
    val _ = address_written(chain, other, sizeof<ptr>)
    val start = tick_count()
    val () = frames(p, r, 60)
    val ms = tick_count() - start
    val () =
        if (addresses(p)).chain = chain then let
            val _ = address_written(chain, own, sizeof<ptr>)
        in
        end else
            ()
    val () = bufn_free(table)
    val () = println!("frames=60 ms=", ms)
in
    fileref_flush(stdout_ref)
end

fn unseen(p: Plat, r: Rend, present: PresentCall): int = let
    val () = frames(p, r, 5)
    val () = unseen_frames(p, r, present)
    val () = frames(p, r, 5)
    val () = test_window_close(p, r)
    val () = println!("live=", mem_live())
in
    0
end

(* A texture made before the device went, and one made after: the name of the first names nothing, and is not given
   again; to free it does nothing. *)
fn lost(p: Plat, r: Rend): int = let
    val before = rend_tex_r8(r, 256, 256)
    val () = frames(p, r, 5)
    val () = unseen_frames(p, r, present_lost)
    val after = rend_tex_r8(r, 256, 256)
    val () = println!("before=", before.name, " after=", after.name)
    val () = rend_tex_free(r, before)
    val () = textures(p, r, 5)
    val () = rend_tex_free(r, after)
    val () = test_window_close(p, r)
    val () = println!("live=", mem_live())
in
    0
end

fn run(p: Plat, r: Rend, what: string): int =
    if what = "occluded" then
        unseen(p, r, present_occluded)
    else if what = "failed" then
        unseen(p, r, present_failed)
    else if what = "lost" then
        lost(p, r)
    else if what = "long" then
        life(p, r, 8)
    else
        life(p, r, 2)

implement main(argc, argv) =
    if argc = 2 then (
        case+ test_window_open() of
        | ~TestWindowNone() => let
                val () = println!("window=none")
            in
                3
            end
        | ~TestWindowOpen(p, r) => run(p, r, argv[1])
    ) else
        2
