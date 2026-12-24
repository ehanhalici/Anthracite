#include "font/native/ownership/font_native_test.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
#include "support/test_font_files.hats"
staload "flag.sats"
staload "data_font/text/font_text_metrics.sats"
staload "os/process.sats"
#include "./../../support/test_fill.hats"

extern fun native_text_metrics_cases(f: !Font): Nat = "ext#native_text_metrics_cases"

fun hit(result: FontTextMetricRead, value: int): bool =
    result.found andalso ieq(result.value, value)

fun absent(result: FontTextMetricRead): bool = not(result.found)

(* A width the test records: the values here are pixel widths; one outside the table's range would
   not be recorded. *)
fun metrics_insert{n:nat}(
    m: &FontTextMetrics >> FontTextMetrics,
    f: !Font,
    b: !Buf,
    n: int(n),
    px: FontPx,
    value: int
): void = let
    val v = int_of_llint(llint_of_any_int(value))
in
    if v < 0 then
        ()
    else if v > 16777215 then
        ()
    else
        font_text_metrics_insert_width(m, f, b, n, px, v)
end

fun collision(m: &FontTextMetrics >> FontTextMetrics, f: !Font): Nat = let
    val an = bufn_make(2)
    val bn = bufn_make(2)
    val () = bufn_set(an, 0, 65)
    val () = bufn_set(an, 1, 97)
    val () = bufn_set(bn, 0, 66)
    val () = bufn_set(bn, 1, 66)
    val a = buf_index_close(an)
    val b = buf_index_close(bn)
    val () = test_fill(a)
    val () = test_fill(b)
    val () = metrics_insert(m, f, a, 2, 16, 123)
    val matched =
        hit(font_text_metrics_lookup(m, f, a, 2, 16), 123)
            andalso absent(font_text_metrics_lookup(m, f, b, 2, 16))
            andalso absent(font_text_metrics_lookup(m, f, a, 2, 24))
    val () = metrics_insert(m, f, b, 2, 16, 456)
    val replaced =
        hit(font_text_metrics_lookup(m, f, a, 2, 16), 123)
            andalso hit(font_text_metrics_lookup(m, f, b, 2, 16), 456)
    val () = buf_free(a)
    val () = buf_free(b)
in
    test_miss(matched andalso replaced)
end

fun fill{n:nat} .<n>. (
    left: int(n),
    m: &FontTextMetrics >> FontTextMetrics,
    f: !Font,
    b: !Buf
): void =
    if left = 0 then
        ()
    else let
        val () = metrics_insert(m, f, b, 1024, 16, 789)
    in
        fill(left - 1, m, f, b)
    end

fun pair{n,i:nat}(b: !BufN(n), i: int(i), choice: int): void =
    if i + 2 <= bufn_capacity(b) then let
        val () = bufn_set(b, i, if ieq(choice, 0) then 65 else 66)
    in
        bufn_set(b, i + 1, if ieq(choice, 0) then 97 else 66)
    end else
        ()

fun pairs{n:nat}(b: !BufN(n), i: int): void = let
    val () = pair(b, 0, i % 2)
    val () = pair(b, 2, (i / 2) % 2)
in
    pair(b, 4, (i / 4) % 2)
end

fun collision_key(b: &Buf >> _, i: int): void = let
    val () = buf_index_var(b)
    val () = pairs(b, i)
in
    buf_unindex_var(b)
end

fun populate{n:nat} .<n>. (
    left: int(n),
    m: &FontTextMetrics >> FontTextMetrics,
    f: !Font,
    b: &Buf >> _,
    i: int
): void =
    if left = 0 then
        ()
    else let
        val () = collision_key(b, i)
        val () = metrics_insert(m, f, b, 6, 16, 100 + i)
    in
        populate(left - 1, m, f, b, i + 1)
    end

fun check{n:nat} .<n>. (
    left: int(n),
    m: !FontTextMetrics,
    f: !Font,
    b: &Buf >> _,
    i: int,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else let
        val () = collision_key(b, i)
        val error = test_miss(hit(font_text_metrics_lookup(m, f, b, 6, 16), 100 + i))
    in
        check(left - 1, m, f, b, i + 1, acc + error)
    end

fun ways(m: &FontTextMetrics >> FontTextMetrics, f: !Font): Nat = let
    var b: Buf = buf_make(6)
    val () = test_fill(b)
    val () = populate(4, m, f, b, 0)
    val errors = check(4, m, f, b, 0, 0)
    val () = populate(1, m, f, b, 4)
    val () = collision_key(b, 4)
    val accepted = hit(font_text_metrics_lookup(m, f, b, 6, 16), 104)
    val () = buf_free(b)
in
    errors + test_miss(accepted)
end

fun arena(m: &FontTextMetrics >> FontTextMetrics, f: !Font): Nat = let
    val b = buf_make(1024)
    val () = buf_zero(b)
    val () = test_fill(b)
    val () = fill(
        1,
        m,
        f,
        b
    ) (* the face keeps its shaping workspace at its high-water size: reach it before counting *)
    val before = mem_live()
    val () = fill(2050, m, f, b)
    val bounded =
        ieq(mem_live(), before) andalso hit(font_text_metrics_lookup(m, f, b, 1024, 16), 789)
    val reload = font_use_file(f, argument_at(3))
    val stale = absent(font_text_metrics_lookup(m, f, b, 1024, 16))
    val () = buf_free(b)
in
    test_miss(bounded andalso reload andalso stale)
end

implement native_text_metrics_cases(f) = let
    val before = mem_live()
    var m = font_text_metrics_make(Off())
    val errors = collision(m, f) + ways(m, f) + arena(m, f)
    val () = font_text_metrics_dispose(m)
    (* The reload inside releases the face cache with its kept shaping workspace, so the end may sit below the start, never above. *)
    val result = errors + test_miss(ile(mem_live(), before))
    val () = println!("event=native_text_metrics errors=", result)
in
    result
end
