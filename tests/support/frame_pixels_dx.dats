(* Direct3D 11: the buffer that is drawn into is copied to a texture the processor may read. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx/gfx.sats"
staload "gfx_gpu/gfx_state.sats"
staload "gfx_dx/dx_object.sats"
staload "gfx_dx/d3d11_c.sats"
staload "gfx_dx/gpu_state.sats"
staload "gfx_dx/dx_device.sats"
staload "gfx_dx/frame_read_airlock.sats"
staload "support/frame_pixels.sats"
#include "support/frame_pixels_sample.hats"

fn frame_not_read(): void = let
    val () = prerrln!("frame_pixels: Direct3D gave no copy of the frame")
in
    anth_die_void()
end

(* A box of the frame as frame_pixels_read is asked for it, inside a frame of rows rows. *)
typedef FrameBox = @{
    x = int,
    y = int,
    w = int,
    h = int,
    rows = int
}

(* The bytes blue, green, red, alpha of the pixels from k on as red, green, blue, alpha. *)
fun told_from{n,k,m:nat | m <= n / 4} .<max(m-k,0)>. (b: !BufN(n), k: int(k), m: int(m)): void =
    if k < m then let
        val pixel = g0int2uint_int_uint(bufn_get32(b, k))
        val red = (pixel >> 16) land 0xFFu
        val blue = (pixel land 0xFFu) << 16
        val told = airlock_int(g0uint2int_uint_int((pixel land 0xFF00FF00u) lor red lor blue))
        val () = bufn_set32(b, k, told)
    in
        told_from(b, k + 1, m)
    end else
        ()

fn bytes_of(n: int): size_t = g0int2uint_int_size(n)

(* The rows of the box from its number i on, the lowest of the frame first. *)
fun rows_from{k:nat} .<k>. (from: PictureOpen, box: FrameBox, to: ptr, left: int(k)): void =
    if left > 0 then let
        val i = box.h - left
        val row = box.rows - 1 - box.y - i
        val start = g0uint_mul_size(bytes_of(row), g0uint2uint_uint_size(from.RowPitch))
        val _ = row_copied(
            ptr_add<byte>(to, bytes_of(4 * box.w * i)),
            ptr_add<byte>(from.pData, g0uint_add_size(start, bytes_of(4 * box.x))),
            bytes_of(4 * box.w)
        )
    in
        rows_from(from, box, to, left - 1)
    end else
        ()

(* A copy of the frame that can be read. *)
fn copy_of(
    device: !Com(DkDevice),
    context: !Com(DkContext),
    frame: !Com(DkTexture)
): [ok:bool] Maybe(DkTexture, ok) = let
    var desc: TextureDesc?
    val () = ID3D11Texture2D_GetDesc(frame, desc)
    val () = desc.Usage := USAGE_STAGING
    val () = desc.BindFlags := 0u
    val () = desc.CPUAccessFlags := READ_BY_PROCESSOR
    val () = desc.MiscFlags := 0u
    var it: Com(DkTexture)?
    val r = texture_create(device, desc, the_null_ptr, it)
in
    case+ dx_made("CreateTexture2D", r, it) of
    | ~None_vt() => None_vt()
    | ~Some_vt(copy) => let
            val () = ID3D11DeviceContext_CopyResource(context, copy, frame)
        in
            Some_vt(copy)
        end
end

fn copy_read(context: !Com(DkContext), copy: !Com(DkTexture), box: FrameBox, to: ptr): void = let
    var texels: PictureOpen?
    val r = picture_open(context, copy, 0u, MAP_READ, 0u, texels)
in
    if r >= 0 then let
        prval () = opt_unsome(texels)
        val tall = airlock_int(box.h)
        val () =
            if tall > 0 then
                rows_from(texels, box, to, tall)
            else
                ()
    in
        picture_close(context, copy, 0u)
    end else let
        prval () = opt_unnone(texels)
    in
        frame_not_read()
    end
end

(* The box, in the order of the card's bytes, into the memory at to, which has room for it. *)
fn frame_read(r: !Rend, box: FrameBox, to: ptr): void = let
    val+ REND(s) = r
    val+ GPU_DX(d) = s.dev
in
    case+ d.target of
    | TargetNone() => frame_not_read()
    | TargetReady(buffer, _) => (
            case+ copy_of(d.device, d.context, buffer) of
            | ~None_vt() => frame_not_read()
            | ~Some_vt(copy) => let
                    val () = copy_read(d.context, copy, box, to)
                in
                    dx_release(copy)
                end
        )
end

fn frame_size(r: !Rend): @(PxNat, PxNat) = let
    val+ REND(s) = r
    val+ GPU_DX(d) = s.dev
in
    @(d.w, d.h)
end

implement frame_pixels_read(r, x, y, w, h, b) = let
    val @(columns, rows) = frame_size(r)
in
    if x < 0 orelse y < 0 orelse w < 1 orelse h < 1 then
        frame_box_failed()
    else if x + w > columns orelse y + h > rows then
        frame_box_failed()
    else if h > bufn_capacity(b) / 4 / w then
        frame_box_failed()
    else let
        val () = frame_read(r, @{x = x, y = y, w = w, h = h, rows = rows}, bufn_ptr(b))
        val all = airlock_int(w * h)
    in
        if all < 0 then
            ()
        else if all <= bufn_capacity(b) / 4 then
            told_from(b, 0, all)
        else
            ()
    end
end

(* A copy that can be read is there only when all that was drawn before it is. *)
implement frame_finish(r) = frame_read(r, @{x = 0, y = 0, w = 0, h = 0, rows = 0}, the_null_ptr)
