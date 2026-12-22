#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"

(* C strings copied into a Buf and compared with one (mem.sats: cstr_len, buf_push_cstr,
   buf_push_cstr_range, buf_has_str_at). Every one of them reads the string once along: the long
   string below takes no measurable time, where a read that starts from the first byte again for each
   byte takes hours. *)
#define LONG_BYTES 4194304

fun holds(b: !Buf, want: string): bool =
    if ieq(buf_len(b), cstr_len(want)) then
        buf_has_str_at(b, 0, want)
    else
        false

(* The bytes from .. to of s, as buf_push_cstr_range takes them, are those of want. *)
fun range_is{f,t:int}(s: string, from: int(f), to: int(t), want: string): Nat = let
    var b = buf_make(1)
    val () = buf_push_cstr_range(b, s, from, to)
    val ok = holds(b, want)
    val () = buf_free(b)
in
    test_miss(ok)
end

fun pushes(): Nat = let
    var b = buf_make(1)
    val () = buf_push_cstr(b, "")
    val empty = holds(b, "")
    val () = buf_push_cstr(b, "ağ")
    val () = buf_push_cstr(b, "ç")
    (* the bytes above 127 are read as they are stored *)
    val second = buf_peek(b, 1)
    and last = buf_peek(b, 4)
    val whole = holds(b, "ağç")
    val () = buf_free(b)
in
    test_miss(empty) + test_miss(ieq(second, 196)) + test_miss(ieq(last, 167)) + test_miss(whole)
end

fun ranges(): Nat =
    range_is("anthracite", 0, 3, "ant")
        + range_is("anthracite", 7, 10, "ite")
        + range_is("anthracite", 7, 99, "ite")
        + range_is("anthracite", ~5, 2, "an")
        + range_is("anthracite", 3, 3, "")
        + range_is("anthracite", 11, 12, "")
        + range_is("", 0, 5, "")

fun comparisons(): Nat = let
    var b = buf_make(1)
    val () = buf_push_cstr(b, "Not.MD")
    val suffix = buf_has_str_at(b, 3, ".MD")
    val nothing = buf_has_str_at(b, 6, "")
    val longer = buf_has_str_at(b, 3, ".MDx")
    val past = buf_has_str_at(b, 7, "")
    val before = buf_has_str_at(b, ~1, "")
    val other_case = buf_has_str_at(b, 3, ".md")
    val folded = buf_has_str_at_ci(b, 3, ".md")
    val folded_other = buf_has_str_at_ci(b, 3, ".mx")
    val () = buf_free(b)
in
    test_miss(suffix)
        + test_miss(nothing)
        + test_miss(not(longer))
        + test_miss(not(past))
        + test_miss(not(before))
        + test_miss(not(other_case))
        + test_miss(folded)
        + test_miss(not(folded_other))
end

fun letters{n:nat} .<n>. (b: &Buf >> _, n: int(n)): void =
    if n > 0 then let
        val () = buf_push(b, 97)
    in
        letters(b, n - 1)
    end else
        ()

fun long_string(): Nat = let
    var source = buf_make(LONG_BYTES)
    val () = letters(source, LONG_BYTES)
    val () = buf_terminate(source)
    var copy = buf_make(1)
    val () = buf_push_cstr(copy, buf_cstr(source))
    val same = buf_has_str_at(copy, 0, buf_cstr(source))
    val copied = buf_len(copy)
    val () = buf_free(copy)
    val () = buf_free(source)
in
    test_miss(same) + test_miss(ieq(copied, LONG_BYTES))
end

implement main0() = let
    val before = mem_live()
    val errors = pushes() + ranges() + comparisons() + long_string()
    val errors = errors + test_miss(ieq(before, mem_live()))
    val () = println!("event=c_string_contracts errors=", errors)
in
    if errors = 0 then () else exit(1)
end
