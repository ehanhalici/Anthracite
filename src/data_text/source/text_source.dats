#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "os/fs_buf.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "data_text/source/text_source.sats"

fun read_owned(fd: int, size: int): TextFileResult = let
  val b = buf_make(size)
  val count = if ieq(size, 0) then 0 else fs_read_buf(fd, b, size)
  val () = fs_close(fd)
in
  if ieq(count, size) then (
    if buf_set_len_checked(b, size) then TextFile(b)
    else let val () = buf_free(b) in TextFileError(count) end)
  else let val () = buf_free(b) in TextFileError(count) end
end

implement text_file_read(path) = let
  val size = fs_size(path)
  val fd = if ige(size, 0) then fs_open_read(path) else ~1
in
  if ilt(fd, 0) then TextFileError(fd) else read_owned(fd, size)
end

fun find_byte {n,p:nat} .<n>. (n: int(n), b: !Buf, p: int(p), ch: int): [q:int | p <= q; q <= p+n] int(q) =
  if n = 0 then p else if ieq(buf_peek(b, p), ch) then p else find_byte(n - 1, b, p + 1, ch)

implement text_line_span(b, p, endpos) = find_byte(endpos - p, b, p, 10)

implement text_find_byte(b, p, endpos, value) = let
  val len = airlock_nat(imax(0, endpos)) val p0 = airlock_nat(imax(0, p))
in if p0 <= len then find_byte(len - p0, b, p0, value) else p end

implement text_line_end(b, p, endpos) = text_find_byte(b, p, endpos, 10)

fun skip_blank {n,p:nat} .<n>. (n: int(n), b: !Buf, p: int(p)): [q:int | p <= q; q <= p+n] int(q) =
  if n = 0 then p else let val c = buf_peek(b, p) in
    if ieq(c, 32) orelse ieq(c, 9) orelse ieq(c, 13) then skip_blank(n - 1, b, p + 1) else p
  end

implement text_skip_span(b, p, endpos) = skip_blank(endpos - p, b, p)

implement text_skip_space(b, p, endpos) = let
  val len = airlock_nat(imax(0, endpos)) val p0 = airlock_nat(imax(0, p))
in if p0 <= len then skip_blank(len - p0, b, p0) else p end

fun hex_digit(c: int): int =
  if ige(c, 48) andalso ile(c, 57) then isub(c, 48)
  else if ige(c, 65) andalso ile(c, 70) then isub(c, 55)
  else if ige(c, 97) andalso ile(c, 102) then isub(c, 87) else ~1

fun hex_run {n,p:nat} .<n>. (n: int(n), b: !Buf, p: int(p), value: int): [q:int | p <= q; q <= p+n] @(int, int(q)) =
  if n = 0 then @(value, p) else let val digit = hex_digit(buf_peek(b, p)) in
    if ilt(digit, 0) then @(value, p)
    else if igt(value, 134217727) then @(~1, p)
    else hex_run(n - 1, b, p + 1, iadd(imul(value, 16), digit))
  end

implement text_hex_span(b, p, endpos) = hex_run(endpos - p, b, p, 0)

implement text_hex(b, p, endpos) = let
  val len = airlock_nat(imax(0, endpos)) val p0 = airlock_nat(imax(0, p))
in if p0 <= len then let val r = hex_run(len - p0, b, p0, 0) val () = p := r.1 in r.0 end else 0 end

fun token_matches {n:nat} .<n>. (
  n: int(n), b: !Buf, p: int, token: string, at: int
): bool =
  if n = 0 then true
  else if ine(buf_peek(b, p), c_str_byte(token, at)) then false
  else token_matches(n - 1, b, iadd(p, 1), token, iadd(at, 1))

fun token_delimiter(c: int): bool =
  ieq(c, 32) orelse ieq(c, 9) orelse ieq(c, 13) orelse ieq(c, 35) orelse ieq(c, 59)

implement text_token_is(b, start, endpos, token) = let
  val size = c_strlen(token)
  val finish = iadd(start, size)
in
  if igt(finish, endpos) then false
  else if ilt(finish, endpos) andalso not(token_delimiter(buf_peek(b, finish))) then false
  else token_matches(airlock_nat(size), b, start, token, 0)
end
