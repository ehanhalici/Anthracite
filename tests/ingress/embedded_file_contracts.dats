(* A file the program carries in itself is read through the door as one that lies on the disk: whole, held to
   the reader's limit, and nothing for a name that is not in the table. argv[1] is a carried file, argv[2] the
   file it was made from. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "ingress/ingress.sats"
staload "effect/need.sats"
staload "os/process.sats"

macdef WHOLE = 2147483647

fun read_named{l:int}(pf: !Ingress | what: string, path: string, limit: int(l)): Buf =
    case+ ingress_read_file(pf | path, limit) of
    | ~FileBytes(b) => let
            val () = println!("event=embedded_file name=", what, " bytes=", buf_len(b))
        in
            b
        end
    | ~FileMissing() => let
            val () = println!("event=embedded_file name=", what, " status=missing")
        in
            buf_make(0)
        end
    | ~FileRejected(e) => let
            val () = println!("event=embedded_file name=", what, " reason=", ingress_error_name(e))
        in
            buf_make(0)
        end

fun told{l:int}(pf: !Ingress | what: string, path: string, limit: int(l)): void =
    buf_free(read_named(pf | what, path, limit))

fun compared(pf: !Ingress | carried: string, source: string): void = let
    val a = read_named(pf | "carried", carried, WHOLE)
    val b = read_named(pf | "source", source, WHOLE)
    val () = println!(
        "event=embedded_file same=",
        buf_len(a) = buf_len(b) andalso buf_range_eq(a, 0, b, 0, buf_len(b))
    )
    val () = buf_free(a)
in
    buf_free(b)
end

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val () = compared(pf | argument_at(1), argument_at(2))
    val () = told(pf | "limited", argument_at(1), 1000)
    val () = told(pf | "unknown", "embedded:no-such-file", WHOLE)
    val () = told(pf | "prefix", "embedded:", WHOLE)
    prval () = ingress_close(pf)
in
    println!("event=embedded_file buf_errors=", test_miss(ieq(before, mem_live())))
end
