(* Direct3D 11 in a window of Windows: a swap chain of two buffers, which the frames are drawn in and shown from in turn.

   What a buffer holds after it was shown is not defined (DXGI_SWAP_EFFECT_FLIP_DISCARD), and the program is not always
   there to draw when Windows asks for the window, so each frame is copied, on the card, before it is shown. While the
   user drags an edge of the window that copy is shown, stretched by Windows to the window's size. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "os/process.sats"
staload "win/win.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "gfx_gpu/render_open.sats"
staload "gfx_dx/dx_device.sats"
staload "win_win32/w32_surface.sats"
staload "surf_dx_win32/surf_state.sats"
staload "surf_dx_win32/dxgi_c.sats"
#include "foundation/checked_ix.hats"

(* ---- The surface ---- *)

(* The device is opened with the renderer: the window alone needs none. *)
implement surface_open(window, w, h) = SurfaceReady(DX_SURFACE_BARE())

implement surface_close(window, surface) =
    case+ surface of
    | ~DX_SURFACE_BARE() => ()
    | ~DX_SURFACE_GONE(_) => ()
    | ~DX_SURFACE(device, context, chain, kept, _) => let
            val () = dx_kept_free(kept)
            val () = dx_release(chain)
            val () = dx_release(context)
        in
            dx_release(device)
        end

(* The card holds the kept frame, and the driver what it needs. *)
implement surface_bytes(surface) = 0

(* ---- The swap chain ---- *)

datavtype FactoryFound =
    | FactoryReady of DxFactory
    | FactoryNone of ()

datavtype ChainMade =
    | ChainReady of DxChain
    | ChainNone of ()

fn factory_of_adapter(adapter: DxAdapter):<1> FactoryFound = let
    var face: FaceName = IID_FACTORY
    var it: DxFactory?
    val r = IDXGIAdapter_GetParent(adapter, face, it)
    val factory = dx_made("GetParent", r, it)
    val () = dx_release(adapter)
in
    case+ factory of
    | ~Some_vt(factory) => FactoryReady(factory)
    | ~None_vt() => FactoryNone()
end

fn factory_of_dxgi(device: DxDxgiDevice):<1> FactoryFound = let
    var it: DxAdapter?
    val r = IDXGIDevice_GetAdapter(device, it)
    val adapter = dx_made("GetAdapter", r, it)
    val () = dx_release(device)
in
    case+ adapter of
    | ~Some_vt(adapter) => factory_of_adapter(adapter)
    | ~None_vt() => FactoryNone()
end

(* What made the adapter the device is of. *)
fn factory_of(device: !DxDevice):<1> FactoryFound = let
    var face: FaceName = IID_DXGI_DEVICE
    var it: DxDxgiDevice?
    val r = ID3D11Device_QueryInterface(device, face, it)
in
    case+ dx_made("QueryInterface", r, it) of
    | ~Some_vt(dxgi) => factory_of_dxgi(dxgi)
    | ~None_vt() => FactoryNone()
end

fn chain_desc(w: PxPos, h: PxPos):<!wrt> ChainDesc = let
    var desc: ChainDesc?
    val () = desc.Width := u_of(w)
    val () = desc.Height := u_of(h)
    val () = desc.Format := CHAIN_FORMAT
    val () = desc.Stereo := 0
    val () = desc.SampleDesc.Count := 1u
    val () = desc.SampleDesc.Quality := 0u
    val () = desc.BufferUsage := CHAIN_DRAWN_IN
    val () = desc.BufferCount := 2u
    val () = desc.Scaling := CHAIN_STRETCHED
    val () = desc.SwapEffect := CHAIN_FLIPPED
    val () = desc.AlphaMode := CHAIN_OPAQUE
    val () = desc.Flags := 0u
in
    desc
end

(* Alt and Enter are keys of the program, not the way to the full screen. *)
fn alt_enter_kept(factory: !DxFactory, window: ptr):<1> void = let
    val r = int_word(IDXGIFactory2_MakeWindowAssociation(factory, window, NO_ALT_ENTER))
in
    if r >= 0 then
        ()
    else
        dx_call_failed("MakeWindowAssociation", r)
end

fn chain_make(device: !DxDevice, window: ptr, w: PxPos, h: PxPos):<1> ChainMade =
    case+ factory_of(device) of
    | ~FactoryNone() => ChainNone()
    | ~FactoryReady(factory) => let
            var desc = chain_desc(w, h)
            var it: DxChain?
            val r = IDXGIFactory2_CreateSwapChainForHwnd(
                factory,
                device,
                window,
                desc,
                the_null_ptr,
                the_null_ptr,
                it
            )
            val chain = dx_made("CreateSwapChainForHwnd", r, it)
            val () = alt_enter_kept(factory, window)
            val () = dx_release(factory)
        in
            case+ chain of
            | ~Some_vt(chain) => ChainReady(chain)
            | ~None_vt() => ChainNone()
        end

(* ---- Opening ---- *)

datavtype Opening =
    (* the device of the renderer, and the surface its frames are shown through *)
    | OpeningDone of (DxBatchDevice, Surface)
    | OpeningNone of ()

(* The call that failed is logged; the device may also be gone. *)
fn given_back(device: DxDevice, context: DxContext):<1> Opening = let
    val () = println!("event=dx_window status=refused lost=", dx_lost_reason(device))
    val () = dx_release(context)
    val () = dx_release(device)
in
    OpeningNone()
end

fn opened_over(device: DxDevice, context: DxContext, chain: DxChain):<1> Opening =
    case+ dx_device_open(device, chain) of
    | ~DxReady(dev) =>
        OpeningDone(dev, DX_SURFACE(device, context, chain, DxKeptNone(), ShowingWell()))
    | ~DxRefused() => let
            val () = dx_release(chain)
        in
            given_back(device, context)
        end

fn opened(window: ptr, w: PxPos, h: PxPos):<1> Opening =
    case+ dx_start() of
    | ~DxNotStarted() => OpeningNone()
    | ~DxStarted(device, context) => (
            case+ chain_make(device, window, w, h) of
            | ~ChainReady(chain) => opened_over(device, context, chain)
            | ~ChainNone() => given_back(device, context)
        )

(* The window's surface is the one the frames are shown through from now on. *)
implement rend_open(p) = let
    val @(w, h) = platform_dimensions(p)
in
    case+ opened(w32_window(p), w, h) of
    | ~OpeningNone() => RendRefused(RendNoDevice())
    | ~OpeningDone(dev, surface) => let
            val () = surface_close(w32_window(p), w32_surface_exchange(p, surface))
        in
            RendReady(render_over(dev))
        end
end

(* ---- Another device ---------------------------------------------------------------------

   A device goes when its driver is updated, resets the card or the card is taken out, and every texture with it. *)

(* What the change needs of the window, and the surface it leaves: a bare one when no device could be had. *)
vtypedef Renewing = @{
    window = ptr,
    w = PxPos,
    h = PxPos,
    surface = Surface
}

fn device_anew(gone: DxBatchDevice, how: &Renewing >> _):<1> DxBatchDevice = let
    val () = dx_device_let_go(gone)
in
    case+ opened(how.window, how.w, how.h) of
    | ~OpeningNone() => gone
    | ~OpeningDone(dev, surface) => let
            val () = dx_device_follows(dev, gone)
            val () = surface_close(how.window, how.surface)
            val () = how.surface := surface
        in
            dev
        end
end

(* The surface of the device that is gone is closed first: a window has one chain at a time. *)
fn renewed(r: !Rend, p: !Plat, surface: Surface):<1> Surface = let
    val window = w32_window(p)
    val () = surface_close(window, surface)
    val @(w, h) = platform_dimensions(p)
    var how: Renewing = @{window = window, w = w, h = h, surface = DX_SURFACE_BARE()}
    val () = render_device_change{Renewing}(r, device_anew, how)
    val @{window = _, w = _, h = _, surface = surface} = how
in
    surface
end

(* The program keeps its notes and goes on saving them, with a picture or without. *)
fn renewal_told(surface: Surface):<1> @(Surface, Presented) =
    case+ surface of
    | DX_SURFACE(_, _, _, _, _) => let
            val () = println!("event=dx_device status=renewed")
        in
            @(surface, PresentedAnew())
        end
    | ~DX_SURFACE_BARE() => let
            val () = println!("event=dx_device status=gone fallback=no_picture")
        in
            @(DX_SURFACE_GONE(mono_ns()), PresentedWell())
        end
    | DX_SURFACE_GONE(_) => @(surface, PresentedWell())

(* ---- The frame ---- *)

(* The time of a frame. *)
macdef FRAME_MICROSECONDS = 16000

(* A frame that nobody sees does not wait for the screen: the program, which draws the next one as soon as this one is
   shown while there is something moving, waits here instead. *)
fn frame_waited():<1> void = let
    (* one that was cut short is as good *)
    val () = seen_int(pause_microseconds(FRAME_MICROSECONDS))
in
end

fn failure_told{r:int}(showing: Showing, r: int(r)):<1> Showing =
    case+ showing of
    | ShowingWell() => let
            val () = dx_call_failed("Present", r)
        in
            ShowingFails()
        end
    | ShowingFails() => ShowingFails()
    | ShowingEnded() => ShowingEnded()

fn loss_logged{r:int}(device: !DxDevice, r: int(r)):<1> void =
    println!(
        "event=dx_device status=lost reason=",
        dx_reason(r),
        " cause=",
        dx_lost_reason(device),
        " fallback=another_device"
    )

fn loss_told{r:int}(device: !DxDevice, showing: Showing, r: int(r)):<1> Showing = let
    val () =
        case+ showing of
        | ShowingWell() => loss_logged(device, r)
        | ShowingFails() => loss_logged(device, r)
        | ShowingEnded() => ()
in
    ShowingEnded()
end

(* The frame in the chain's next buffer is shown when the screen is drawn next. *)
fn shown(device: !DxDevice, chain: !DxChain, showing: Showing):<1> Showing = let
    val r = int_word(IDXGISwapChain1_Present(chain, 1u, 0u))
in
    case+ dx_answer(r) of
    | DxDone() => ShowingWell()
    | DxOccluded() => let
            val () = frame_waited()
        in
            ShowingWell()
        end
    | DxFailed() => let
            val () = frame_waited()
        in
            failure_told(showing, r)
        end
    | DxLost() => let
            val () = frame_waited()
        in
            loss_told(device, showing, r)
        end
end

implement surface_exposed(window, surface) =
    case+ surface of
    | DX_SURFACE_BARE() => ()
    | DX_SURFACE_GONE(_) => ()
    | @DX_SURFACE(device, context, chain, kept, showing) => let
            val () =
                if dx_frame_again(context, chain, kept) then
                    showing := shown(device, chain, showing)
                else
                    ()
        in
            fold@(surface)
        end

datatype Shown =
    | PictureStays
    (* it is time to ask for another device *)
    | PictureEnded

(* Between two tries to get a device, in nanoseconds: a driver that is being updated takes seconds. *)
macdef DEVICE_TRIED_EVERY = 1000000000LL

fn gone_shown(tried: TriedAt):<1> Shown =
    if llint_sub(mono_ns(), tried) >= DEVICE_TRIED_EVERY then
        PictureEnded()
    else let
        val () = frame_waited()
    in
        PictureStays()
    end

fn surface_shown(surface: !Surface >> _):<1> Shown =
    case+ surface of
    | DX_SURFACE_BARE() => PictureStays()
    | DX_SURFACE_GONE(tried) => gone_shown(tried)
    | @DX_SURFACE(device, context, chain, kept, showing) => let
            val () = kept := dx_frame_keep(device, context, chain, kept)
            val () = showing := shown(device, chain, showing)
            val what = (
                case+ showing of
                | ShowingWell() => PictureStays()
                | ShowingFails() => PictureStays()
                | ShowingEnded() => PictureEnded()
            ): Shown
        in
            fold@(surface);
            what
        end

(* The surface is out of the window while its frame is shown: nothing here runs the window function, which alone would
   ask for it. *)
implement rend_present(r, p) = let
    val surface = w32_surface_exchange(p, DX_SURFACE_BARE())
    val @(surface, presented) = (
        case+ surface_shown(surface) of
        | PictureStays() => @(surface, PresentedWell())
        | PictureEnded() => renewal_told(renewed(r, p, surface))
    ): @(Surface, Presented)
    val () = surface_close(w32_window(p), w32_surface_exchange(p, surface))
in
    presented
end
