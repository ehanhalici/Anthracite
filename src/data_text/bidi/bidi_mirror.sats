staload "mem.sats"
(* n rows of 2 words (scalar, mirrored scalar), sorted; capacity c covers them. *)
datavtype BidiMirrors = {c,n:nat | 8*n <= c} BidiMirrors of (BufN(c), int(n))
datatype MirrorFailure = MirrorIo | MirrorData
typedef MirrorError = @{failure=MirrorFailure,code=int}
datavtype MirrorLoad = MirrorsLoaded of BidiMirrors | MirrorsRejected of MirrorError
fun bidi_mirrors_load(path: string): MirrorLoad
fun bidi_mirrors_parse(source: !Buf): MirrorLoad
fun bidi_mirror_codepoint(data: !BidiMirrors, cp: int, level: int): int
fun bidi_mirrors_dispose(data: BidiMirrors): void
