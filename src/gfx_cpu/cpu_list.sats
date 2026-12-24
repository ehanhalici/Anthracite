(* The drawing of a frame as it is written down, before a pixel is touched: one flat piece for each
   thing drawn, in the order it is drawn. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_place.sats"
staload "gfx_cpu/cpu_round.sats"
staload "gfx_cpu/cpu_bands.sats"
staload "gfx_cpu/cpu_textures.sats"

(* n things of one type in storage that is kept from frame to frame: only a longer list than any
   before asks for memory. *)
datavtype Listed(a:t@ype,n:int) =
    {m:nat | n <= m; m <= SZ_MAX}{l:addr} LISTED(a, n) of (int(n), int(m), arrayptr(a, l, m))

fun{a:t@ype} listed_make():<1> Listed(a, 0)
fun{a:t@ype} listed_free{n:nat}(all: Listed(a, n)):<1> void
fun{a:t@ype} listed_add{n:nat}(all: !Listed(a, n) >> Listed(a, n + 1), x: a):<1> void
fun{} listed_count{a:t@ype}{n:nat}(all: !Listed(a, n)):<> [n <= SZ_MAX] int(n)
fun{a:t@ype} listed_at{n:nat}{i:nat | i < n}(all: !Listed(a, n), i: int(i)):<> a
fun{a:t@ype} listed_empty{n:nat}(all: !Listed(a, n) >> Listed(a, 0)):<!wrt> void

datatype PieceKind =
    (* one colour *)
    | PieceFill
    (* a colour that runs down to another one *)
    | PieceGradient
    (* a colour through the coverage of a texture *)
    | PieceCover
    (* the pixels of a texture, multiplied by a colour *)
    | PiecePicture
    (* a rectangle with round corners *)
    | PieceRound
    (* the frame as it is by now is kept for the blurs that follow *)
    | PieceCapture
    | PieceBlur

typedef Piece = @{
    kind = PieceKind,
    (* the pixels it reaches, inside its clip *)
    box = PixelBox,
    color = Pixel,
    texture = TexName,
    (* the number of the round rectangle among the shapes, or the radius of the blur *)
    place = [i:nat] int(i),
    (* the way over the texture; down a gradient the way from its upper edge (0) to its lower one *)
    across = Walk,
    down = Walk,
    (* where a gradient runs to *)
    lower = Pixel
}

vtypedef Pieces(n:int) = Listed(Piece, n)
vtypedef Shapes(n:int) = Listed(RoundShape, n)

fun piece_fill(box: PixelBox, color: Pixel):<> Piece
(* That of a blur. *)
fun piece_radius(p: Piece):<> PxPos
(* All that decides what the piece paints. What it paints with and does not hold itself comes as a
   number of its own: the stamp of the texels, the digest of the round shape or of the captured frame. *)
fun piece_digest(p: Piece, source: ullint):<> Digest
fun shape_digest(s: RoundShape):<> Digest
