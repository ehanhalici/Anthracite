#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_font/sfnt/sfnt.sats"

fun probe(face: !SfntFace, cp: Nat): void = let
    val gid = sfnt_glyph(face, cp)
    val metric = sfnt_glyph_metrics(face, gid)
in
    println!(
        "event=font_metric cp=",
        cp,
        " gid=",
        gid,
        " advance=",
        metric.advance,
        " bearing=",
        metric.bearing
    )
end

fun probes(face: !SfntFace): void = let
    val () = probe(face, 65)
    val () = probe(face, 304)
    val () = probe(face, 351)
    val () = probe(face, 1576)
    val () = probe(face, 1614)
    val () = probe(face, 1615)
    val () = probe(face, 64830)
in
    probe(face, 64831)
end

fun error_code(error: SfntError): string =
    case+ error.kind of
    | SfntReadError() => "io"
    | SfntDirectoryError() => "directory"
    | SfntContainerError() => "container"
    | SfntOutlineError() => "outline"
    | SfntMetricsError() => "metrics"
    | SfntCharacterMapError() => "cmap"
    | SfntLocationsError() => "loca"

fun run(path: string): int =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(error) => let
            val () = println!("event=font_probe status=rejected reason=", error_code(error))
        in
            1
        end
    | ~LoadedSfnt(face) => let
            val info = sfnt_info(face)
            val () = println!(
                "event=font_probe status=accepted units=",
                info.units,
                " glyphs=",
                info.glyphs
            )
            val () = probes(face)
            val () = sfnt_dispose(face)
        in
            0
        end

implement main0() =
    if argument_count() <> 2 then
        exit(2)
    else if run(argument_at(1)) > 0 then
        exit(1)
    else
        ()
