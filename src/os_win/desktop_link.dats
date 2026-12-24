#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "mem.sats"
staload "os/cstr.sats"
staload "os_win/desktop_link.sats"

fn lower(c: ByteValue):<> ByteValue = if c < 65 then c else if c > 90 then c else c + 32

(* Whether url starts with scheme, small letters and a ':', in either case. *)
fun starts_with{n,m,i:nat | i <= n; i <= m} .<m-i>. (
    url: string(n),
    scheme: string(m),
    i: size_t(i)
):<> bool =
    if string_is_atend(scheme, i) then
        true
    else if string_is_atend(url, i) then
        false
    else let
        val a = byte_nat(byte_of_uint(char2u2uint0(string_get_at(url, i))))
        val b = byte_nat(byte_of_uint(char2u2uint0(string_get_at(scheme, i))))
    in
        if lower(a) = b then
            starts_with(url, scheme, succ(i))
        else
            false
    end

(* Whether every byte from i on may stand in a link; one behind the scheme is asked for. *)
fun is_plain_from{n,i:nat | i <= n} .<n-i>. (url: string(n), i: size_t(i)):<> bool =
    if string_is_atend(url, i) then
        true
    else let
        val c = byte_nat(byte_of_uint(char2u2uint0(string_get_at(url, i))))
    in
        if c <= 32 then
            false
        else if c = 34 then
            false
        else if c = 127 then
            false
        else
            is_plain_from(url, succ(i))
    end

(* A link of the scheme that has a body. *)
fn is_link_of{n:nat}(url: string(n), scheme: string):<> bool = let
    val scheme = airlock_string(scheme)
in
    if starts_with(url, scheme, i2sz(0)) then
        string1_length(url) > string1_length(scheme)
    else
        false
end

fn is_outside{n:nat}(url: string(n)):<> bool =
    if is_link_of(url, "http://") then
        true
    else if is_link_of(url, "https://") then
        true
    else
        is_link_of(url, "mailto:")

implement link_kind(url) = let
    val url = airlock_string(url)
in
    if not(is_outside(url)) then
        LinkRefused()
    else if is_plain_from(url, i2sz(0)) then
        LinkOutside()
    else
        LinkRefused()
end
