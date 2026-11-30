(* The face opened when the configuration names no font (ui_font_pick.sats):
   - the embedded default face is chosen when the catalogue holds it, wherever it is listed;
   - without it (absent, or only a prefix of a listed path, or no default at all) the first face
     whose name holds "Regular" is chosen, and row 0 when none does;
   - a configuration that names a font keeps it, and an empty catalogue names nothing;
   - the executable's own catalogue opens its build-time default face. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/common/ui_font_pick.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_embedded.sats"

macdef CATALOGUE_BYTES = 256
macdef META_RECORD_BYTES = 16

vtypedef Catalogue = @{
    paths = Buf,
    names = Buf,
    meta = Buf,
    count = int
}

fun words{c,i:nat}(meta: !BufN(c), i: int(i), poff: int, plen: int, noff: int, nlen: int): void =
    if 16 * i + 16 <= bufn_capacity(meta) then let
        val () = bufn_set32(meta, 4 * i, poff)
        val () = bufn_set32(meta, 4 * i + 1, plen)
        val () = bufn_set32(meta, 4 * i + 2, noff)
    in
        bufn_set32(meta, 4 * i + 3, nlen)
    end else
        println!("event=font_pick_contracts status=rejected reason=meta_capacity")

fun add{i:nat}(c: &Catalogue >> _, i: int(i), path: string, name: string): void = let
    val poff = buf_len(c.paths)
    val noff = buf_len(c.names)
    val () = buffer_append_string(c.paths, path)
    val () = buffer_append_string(c.names, name)
    val () = buf_ensure(c.meta, imul(iadd(i, 1), META_RECORD_BYTES))
    val () = buf_index_var(c.meta)
    val () = words(c.meta, i, poff, c_strlen(path), noff, c_strlen(name))
    val () = buf_unindex_var(c.meta)
in
    c.count := iadd(i, 1)
end

fun empty(): Catalogue =
    @{
        paths = buf_make(CATALOGUE_BYTES),
        names = buf_make(CATALOGUE_BYTES),
        meta = buf_make(CATALOGUE_BYTES),
        count = 0
    }

fun dispose(c: Catalogue): void = let
    val () = buf_free(c.paths)
    val () = buf_free(c.names)
in
    buf_free(c.meta)
end

(* Listed by name as the build lists them: the default face is neither first nor first regular. *)
fun sample(): Catalogue = let
    var c = empty()
    val () = add(c, 0, "embedded:AaaMono-Bold", "AaaMono-Bold")
    val () = add(c, 1, "embedded:JetBrainsMono-Regular", "JetBrainsMono-Regular")
    val () = add(c, 2, "embedded:SourceCodePro-Regular", "SourceCodePro-Regular")
    val () = add(c, 3, "embedded:ZedMono-regular", "ZedMono-regular")
in
    c
end

(* Whether ui_font_fill_default leaves `expected` in a configuration path that starts as `named`. *)
fun filled(c: &Catalogue >> _, named: string, preferred: string, expected: string): bool = let
    var fpath = buf_make(CATALOGUE_BYTES)
    val () = buffer_append_string(fpath, named)
    val () = ui_font_fill_default(fpath, c.names, c.paths, c.meta, c.count, preferred)
    val ok = ieq(c_strcmp(buffer_c_string(fpath), expected), 0)
    val () = buf_free(fpath)
in
    ok
end

fun selection_ok(): bool = let
    var c = sample()
    val present = filled(c, "", "embedded:SourceCodePro-Regular", "embedded:SourceCodePro-Regular")
    val absent = filled(c, "", "embedded:NotListed-Regular", "embedded:JetBrainsMono-Regular")
    val prefixed = filled(c, "", "embedded:SourceCodePro", "embedded:JetBrainsMono-Regular")
    val nodefault = filled(c, "", "", "embedded:JetBrainsMono-Regular")
    val () = println!(
        "event=font_pick_choice present=",
        present,
        " absent=",
        absent,
        " prefix=",
        prefixed,
        " no_default=",
        nodefault
    )
    val () = dispose(c)
in
    present andalso absent andalso prefixed andalso nodefault
end

fun fallback_ok(): bool = let
    var c = empty()
    val () = add(c, 0, "embedded:AaaMono-Bold", "AaaMono-Bold")
    val () = add(c, 1, "embedded:BbbMono-Italic", "BbbMono-Italic")
    val none = filled(c, "", "embedded:NotListed-Regular", "embedded:AaaMono-Bold")
    val () = dispose(c)
    var e = empty()
    val nothing = filled(e, "", "embedded:SourceCodePro-Regular", "")
    val () = dispose(e)
    val () = println!("event=font_pick_fallback no_regular=", none, " empty_catalogue=", nothing)
in
    none andalso nothing
end

fun fill_ok(): bool = let
    var c = sample()
    val lowercase = filled(c, "", "embedded:ZedMono-regular", "embedded:ZedMono-regular")
    val named = filled(
        c,
        "embedded:JetBrainsMono-Regular",
        "embedded:SourceCodePro-Regular",
        "embedded:JetBrainsMono-Regular"
    )
    val file = filled(c, "/fonts/Other.ttf", "embedded:SourceCodePro-Regular", "/fonts/Other.ttf")
    val () = dispose(c)
    val () = println!(
        "event=font_pick_fill default_last=",
        lowercase,
        " named_kept=",
        named,
        " file_kept=",
        file
    )
in
    lowercase andalso named andalso file
end

(* With no default built in (fonts/ absent) nothing is asserted beyond the rules above. *)
fun embedded_ok(): bool = let
    var c = empty()
    var count: int = 0
    val () = font_list_embedded(c.paths, c.names, c.meta, count)
    val () = c.count := count
    val default = embedded_font_default_ref()
    val opened = filled(c, "", default, default)
    val ok = ieq(c_strlen(default), 0) orelse opened
    val () = println!("event=font_pick_embedded default=", default, " count=", count, " ok=", ok)
    val () = dispose(c)
in
    ok
end

implement main0() =
    if selection_ok() andalso fallback_ok() andalso fill_ok() andalso embedded_ok() then
        ()
    else
        exit(1)
