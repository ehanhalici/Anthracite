staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/bidi/bidi_types.sats"

(* A row: a scalar and its mirrored scalar. *)
typedef MirrorRow = @{
    cp = UnicodeScalar,
    mirror = UnicodeScalar
}

(* n rows, ascending by scalar, in a typed column of c places, c kept for its release. *)
datavtype BidiMirrorsOf(n:int) =
    | {c:nat | 0 <= n; n <= c; 8 * c <= SZ_MAX}{l:addr} BidiMirrors(n) of (
          arrayptr(MirrorRow, l, c),
          int(c),
          int(n)
      )

vtypedef BidiMirrors = [n:nat] BidiMirrorsOf(n)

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
(* The mirrored scalar of cp at an odd level, else cp itself. *)
fun bidi_mirror_codepoint(data: !BidiMirrors, cp: UnicodeScalar, level: BidiLevel):<1> UnicodeScalar
fun bidi_mirror_count{n:nat}(data: !BidiMirrorsOf(n)):<> int(n)
fun bidi_mirrors_dispose(data: BidiMirrors):<1> void
