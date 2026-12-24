(* Which file is the card the compositor draws with, and which ways its pixels can lie: what is decided about
   numbers alone. Pure, but for the memory of a path. *)
staload "mem.sats"
staload "win_wl/wl_surface.sats"

(* ---- The render node ---- *)

(* The numbers Linux gives render nodes: 64 of them (include/drm/drm_file.h, DRM_MINOR_RENDER, and 64 to a
   kind). A render node draws and does nothing else; the card's other node, which can also take over a screen,
   is never named here. *)
stadef RENDER_FIRST = 128
stadef RENDER_END = 192

macdef RENDER_FIRST = 128
macdef RENDER_END = 192

typedef RenderNumber = [k:int | RENDER_FIRST <= k; k < RENDER_END] int(k)

(* The two numbers of a device in its dev_t, of 12 and 20 bits; where makedev puts them is Linux's own
   (sys/sysmacros.h of its C libraries). *)
fun device_major(device: Wide):<> natLt(4096)
fun device_minor(device: Wide):<> natLt(1048576)

(* There is something at this path when the render node of that number is of the same card as the device, which
   may be either node of it. A C string. *)
fun node_of_card(device: Wide, k: RenderNumber):<1> Buf
(* The node itself, a C string. *)
fun node_path(k: RenderNumber):<1> Buf

(* ---- How pixels lie ---- *)

(* DRM_FORMAT_MOD_INVALID (drm_fourcc.h): the pixels lie as the driver chose, and nobody says how. *)
macdef MODIFIER_UNSAID = 0x00FFFFFFFFFFFFFFULL

(* Whether a buffer of such pixels can be told to the compositor: the modifier says how they lie, and the card
   keeps them in one plane. *)
fun modifier_usable(modifier: Wide, planes: [n:int] int(n)):<> bool
