#ifndef ANTHRACITE_TEST_COMPARE_HATS
#define ANTHRACITE_TEST_COMPARE_HATS

(* Comparisons of plain test numbers. The program itself compares with = <> < <= > >=, whose
   result keeps what the types know of the two sides. *)

fun ieq(a: int, b: int): bool = a = b

fun ine(a: int, b: int): bool = a <> b

fun ilt(a: int, b: int): bool = a < b

fun igt(a: int, b: int): bool = a > b

fun ile(a: int, b: int): bool = a <= b

fun ige(a: int, b: int): bool = a >= b

#endif
