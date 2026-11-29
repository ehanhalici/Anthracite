staload "data_text/source/text_source.sats"
staload "mem.sats"

(* n rows of 2 words (scalar, mirrored scalar), sorted; capacity c covers them. *)
datavtype BidiMirrors =
    {c,n:nat | 8 * n <= c} BidiMirrors of (BufN(c), int(n))

datatype MirrorFailure =
      MirrorIo
    | MirrorData

typedef MirrorError = @{
    failure = MirrorFailure,
    code = int
}

datavtype MirrorLoad =
      MirrorsLoaded of BidiMirrors
    | MirrorsRejected of MirrorError

fun bidi_mirrors_load(input: TextFileResult): MirrorLoad
fun bidi_mirrors_parse(source: !Buf): MirrorLoad
(* The mirrored scalar of cp at an odd level, else cp itself; a negative cp is no scalar and is logged and read as 0. *)
fun bidi_mirror_codepoint(data: !BidiMirrors, cp: int, level: int): [r:nat] int(r)
fun bidi_mirrors_dispose(data: BidiMirrors): void
