#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "os/fs_buf.sats"
staload "data_text/source/text_source.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/property_source.sats"
staload "data_text/unicode/property_writer.sats"

(* The table of a dense buffer that holds every scalar (4 bytes each), or None_vt for a smaller one. *)
fun encoded_indexed{kind:int}{d:nat}(
    domain: PropertyDomain(kind),
    dense: !BufN(d)
): Option_vt(Buf) =
    if bufn_capacity(dense) >= 4 * 1114112 then
        Some_vt(property_encode(domain, dense))
    else
        None_vt()

fun encoded{kind:int}(domain: PropertyDomain(kind), dense: &Buf): Option_vt(Buf) = let
    val () = buf_index_var(dense)
    val bytes = encoded_indexed(domain, dense)
    val () = buf_unindex_var(dense)
in
    bytes
end

(* The rows of the source file in a dense buffer that holds every scalar; false for a smaller one,
   an unreadable file or an invalid row. *)
fun loaded_indexed{kind:int}{d:nat}(
    domain: PropertyDomain(kind),
    input: TextFileResult,
    dense: !BufN(d)
): bool =
    if bufn_capacity(dense) >= 4 * 1114112 then (
        case+ property_source_read(domain, input, dense) of
        | PropertySourceLoaded() => true
        | PropertySourceUnreadable() => false
        | PropertySourceInvalid() => false
    ) else let
        val () = text_file_free(input)
    in
        false
    end

fun loaded{kind:int}(domain: PropertyDomain(kind), input: TextFileResult, dense: &Buf): bool = let
    val () = buf_index_var(dense)
    val ok = loaded_indexed(domain, input, dense)
    val () = buf_unindex_var(dense)
in
    ok
end

(* The encoded table reaches the output file atomically (the generator, not the parser, writes). *)
fun write_encoded(bytes: Option_vt(Buf), path: string): bool =
    case+ bytes of
    | ~None_vt() => false
    | ~Some_vt(b) => let
            val n = buf_len(b)
            val written = fs_write_buf(path, b, n)
            val () = buf_free(b)
        in
            ieq(written, 1)
        end

fun domain_of(name: string): Option_vt(AnyPropertyDomain) =
    if ieq(c_strcmp(name, "word"), 0) then
        Some_vt(WordProperty())
    else if ieq(c_strcmp(name, "bidi"), 0) then
        Some_vt(BidiProperty())
    else if ieq(c_strcmp(name, "joining"), 0) then
        Some_vt(JoiningProperty())
    else if ieq(c_strcmp(name, "line"), 0) then
        Some_vt(LineProperty())
    else if ieq(c_strcmp(name, "east-asian"), 0) then
        Some_vt(EastAsianProperty())
    else if ieq(c_strcmp(name, "category"), 0) then
        Some_vt(CategoryProperty())
    else if ieq(c_strcmp(name, "ignorable"), 0) then
        Some_vt(IgnorableProperty())
    else if ieq(c_strcmp(name, "modifier-mark"), 0) then
        Some_vt(ModifierMarkProperty())
    else
        None_vt()

fun compile{kind:int}(domain: PropertyDomain(kind)): bool = let
    var dense: Buf = buf_make(imul(UNICODE_SCALAR_LIMIT, 4))
    val read = loaded(domain, text_file_read(c_argv(2)), dense)
    val ok =
        if read then
            write_encoded(encoded(domain, dense), c_argv(3))
        else
            false
    val () = buf_free(dense)
in
    ok
end

implement main0() =
    if ine(c_argc(), 4) then
        exit(2)
    else
        case+ domain_of(c_argv(1)) of
        | ~None_vt() => exit(2)
        | ~Some_vt(domain) => if compile(domain) then () else exit(1)
