staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/bidi/bidi_types.sats"

(* n rows of 2 words (scalar, mirrored scalar), sorted; capacity c covers them (c is a size). *)
datavtype BidiMirrors =
    {c,n:nat | 8 * n <= c; c <= SZ_MAX} BidiMirrors of (BufN(c), int(n))

datatype MirrorFailure =
      MirrorIo
    | MirrorData

typedef MirrorError = @{
    failure = MirrorFailure,
    (* the door's reason: the reader's for a read error, IngressMalformed for bad data *)
    cause = IngressError
}

datavtype MirrorLoad =
      MirrorsLoaded of BidiMirrors
    | MirrorsRejected of MirrorError

fun bidi_mirrors_load(input: TextFileResult):<1> MirrorLoad
fun bidi_mirrors_parse(source: !Buf):<1> MirrorLoad
(* The mirrored scalar of cp at an odd level, else cp itself; a negative cp is no scalar and is logged and read as 0. *)
fun bidi_mirror_codepoint(data: !BidiMirrors, cp: int, level: BidiLevel):<1> [r:nat] int(r)
fun bidi_mirrors_dispose(data: BidiMirrors):<1> void
