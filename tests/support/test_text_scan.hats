#ifndef ANTHRACITE_TEST_TEXT_SCAN_HATS
#define ANTHRACITE_TEST_TEXT_SCAN_HATS

staload "mem.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_text/source/text_fields.sats"

(* Untyped readers for test fixtures, named test_text_* so they never share a name with the typed
   scans of data_text/source. The scans of data_text/source take a typed range
   [p, endpos] with p a natural at most endpos; fixture parsers walk plain int positions, so these
   adapters (test code only) bring a position into that range once: a position past the end is
   returned unchanged (an empty range), a negative one is logged and returned unchanged (or read
   as no value / no token). *)

fn test_scan_rejected(): void =
    println!("event=text_source status=rejected reason=negative_position")

fn test_text_find_byte(b: !Buf, p: int, endpos: int, value: natLt(256)): int = let
    val [e:int] len = airlock_int(endpos)
    val [s:int] p0 = airlock_int(p)
in
    if p0 < 0 then let
        val () = test_scan_rejected()
    in
        p
    end else if p0 <= len then
        text_find_span(b, p0, len, value)
    else
        p
end

fn test_text_line_end(b: !Buf, p: int, endpos: int): int = test_text_find_byte(b, p, endpos, 10)

fn test_text_skip_space(b: !Buf, p: int, endpos: int): int = let
    val [e:int] len = airlock_int(endpos)
    val [s:int] p0 = airlock_int(p)
in
    if p0 < 0 then let
        val () = test_scan_rejected()
    in
        p
    end else if p0 <= len then
        text_skip_span(b, p0, len)
    else
        p
end

(* The hex value at p (p moves past its digits); 0 for an empty range or a negative p. *)
fn test_text_hex(b: !Buf, p: &int >> _, endpos: int): int = let
    val [e:int] len = airlock_int(endpos)
    val [s:int] p0 = airlock_int(p)
in
    if p0 < 0 then let
        val () = test_scan_rejected()
    in
        0
    end else if p0 <= len then let
        val r = text_hex_span(b, p0, len)
        val () = p := r.1
    in
        r.0
    end else
        0
end

(* The start of field index, or finish (a negative index names no field, and a start past finish
   has no field after it). *)
fn test_text_field(b: !Buf, start: int, finish: int, index: int): int = let
    val [e:int] len = airlock_int(finish)
    val [s:int] p0 = airlock_int(start)
    val [i:int] n = airlock_int(index)
in
    if n < 0 then
        finish
    else if p0 < 0 then let
        val () = test_scan_rejected()
    in
        start
    end else if p0 <= len then
        text_field_span(b, p0, len, n)
    else if n = 0 then
        start
    else
        finish
end

(* The untyped counterpart of text_token_is of data_text/source: the body calls that typed scan
   by its own name, which this test name no longer shadows. *)
fn test_text_token_is(b: !Buf, start: int, endpos: int, token: string): bool = let
    val [e:int] len = airlock_int(endpos)
    val [s:int] p0 = airlock_int(start)
in
    if p0 < 0 then
        false
    else if p0 <= len then
        text_token_is(b, p0, len, token)
    else
        false
end

#endif
