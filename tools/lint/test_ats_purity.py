#!/usr/bin/env python3
"""Rule-by-rule contracts for tools/lint/ats_purity.py (positive and negative)."""

import contextlib
import io
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import tomllib
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ats_purity as gate  # noqa: E402

CFG = gate.Config.load(gate.CONFIG)
APPROVED_ASSUMES = {path: f"assume {name} = {name}_\n" for name, path in CFG.assume.items()}


def rules(files: dict, *enabled: str) -> list:
    tree = dict(APPROVED_ASSUMES)
    tree.update(files)
    found = gate.check(tree, CFG, set(enabled or gate.RULES))
    return [(v.path, v.rule) for v in found]


def one(text: str, *enabled: str, path: str = "src/x/sample.dats") -> list:
    return [r for p, r in rules({path: text}, *enabled) if p == path]


class Lexer(unittest.TestCase):
    def test_comments_and_strings_are_ignored(self):
        text = '(* case- $UNSAFE (* nested castfn *) g1ofg0 *)\n// while\nval s = "praxi case-"\n'
        self.assertEqual(one(text), [])

    def test_char_literals_do_not_open_strings(self):
        self.assertEqual(one("val q = '\"'\nval r = '\\''\n"), [])


class Rules(unittest.TestCase):
    def test_ingress_open(self):
        main = "src/program.dats"
        self.assertIn("ATS023", one("val (pf | ()) = ingress_open()\n"))
        self.assertEqual(one("val (pf | ()) = ingress_open()\n", "ATS023", path=main), [])
        twice = "val (a | ()) = ingress_open()\nval (b | ()) = ingress_open()\n"
        self.assertIn("ATS023", one(twice, "ATS023", path=main))
        self.assertIn("ATS023", one("implement main0() = ()\n", "ATS023", path=main))
        self.assertEqual(one("val (pf | ()) = ingress_open()\n", "ATS023", path="tests/x/t.dats"), [])
        entry = "src/ui_workspace/workers/worker_context.dats"
        self.assertIn("ATS023", one("val (w | ()) = ingress_worker_open()\n", "ATS023"))
        self.assertEqual(one("val (w | ()) = ingress_worker_open()\n", "ATS023", path=entry), [])
        twice_w = "val (a | ()) = ingress_worker_open()\nval (b | ()) = ingress_worker_open()\n"
        self.assertIn("ATS023", one(twice_w, "ATS023", path=entry))

    def test_unsafe(self):
        self.assertIn("ATS001", one('staload UN = "prelude/SATS/unsafe.sats"\n'))
        self.assertIn("ATS001", one("val x = $UNSAFE.cast{int}(p)\n"))

    def test_axioms(self):
        self.assertIn("ATS002", one("extern castfn c(x: int): uint\n"))
        self.assertIn("ATS002", one("praxi lemma(): [false] void\n"))
        self.assertIn("ATS002", one("prfun lemma {n:nat} (): [n >= 0] void\n", path="src/x/l.sats"))
        proved = {"src/x/l.sats": "prfun lemma(): void\n",
                  "src/x/l.dats": "primplement lemma() = ()\n"}
        self.assertNotIn("ATS002", [r for _, r in rules(proved, "ATS002")])
        self.assertEqual(one("prfn lemma(): void = ()\n", "ATS002"), [])

    def test_assume(self):
        self.assertIn("ATS003", one("assume Tabs = ptr\n"))
        self.assertIn("ATS003", one("assume Buf = Buf_\n"))  # second, wrong file
        missing = dict(APPROVED_ASSUMES)
        del missing[CFG.assume["Buf"]]
        self.assertIn("ATS003", [r for _, r in gate_check(missing)])

    def test_static_lift(self):
        self.assertIn("ATS004", one("val i = g1ofg0(n)\n"))
        self.assertIn("ATS004", one("val i = g0ofg1(n)\n"))
        self.assertEqual(one("val i = airlock_int(n)\n", "ATS004"), [])

    def test_exhaustive(self):
        self.assertIn("ATS005", one("val y = case- x of | A() => 0\n"))
        self.assertIn("ATS005", one("val y = case x of | A() => 0\n"))
        self.assertIn("ATS005", one("val- Some_vt(v) = opt\n"))
        self.assertIn("ATS005", one("val ~Some_vt(v) = opt\n"))
        self.assertEqual(one("val+ ~Pair(a, b) = p\nval y = case+ x of | A() => 0\n", "ATS005"), [])

    def test_wildcards(self):
        self.assertIn("ATS006", one("fun f(k: K): int = case+ k of | A() => 1 | _ => 0\n"))
        self.assertIn("ATS006", one("fun f(k: K): int = case+ k of | ~A() => 1 | rest => g(rest)\n"))
        self.assertEqual(one("fun f(n: int): int = case+ n of | 1 => 1 | 0x2 => 2 | _ => 0\n", "ATS006"), [])
        self.assertEqual(one("fun f(c: char): int = case+ c of | 'a' => 1 | _ => 0\n", "ATS006"), [])
        self.assertEqual(one("fun f(b: bool): int = case+ b of | true => 1 | false => 0\n", "ATS006"), [])
        nested = ("fun f(k: K, n: int): int = case+ k of\n"
                  "  | A() => (case+ n of | 1 => 1 | _ => 0)\n  | B() => 2\n")
        self.assertEqual(one(nested, "ATS006"), [])
        self.assertIn("ATS006", one("fun f(a: K, b: K): bool = case+ (a, b) of | (A(), A()) => true | (_, _) => false\n"))
        sub_wildcard = "fun f(k: K): int = case+ k of | A(_) => 1 | B(_, _) => 2\n"
        self.assertEqual(one(sub_wildcard, "ATS006"), [])

    def test_inline_c_and_bindings(self):
        self.assertIn("ATS007", one("%{^\nint f(void) { return 1; }\n%}\n"))
        self.assertIn("ATS008", one('extern fun f(): int = "mac#f"\n'))
        self.assertIn("ATS008", one('fun f(): int = "mac#anth_die_int"\n', path="src/os_posix/files_c.sats"))
        exported = {"src/x/e.sats": 'fun f(): int = "mac#anth_f"\n',
                    "src/x/e.dats": "implement f() = 1\n"}
        self.assertNotIn("ATS008", [r for _, r in rules(exported, "ATS008")])
        self.assertEqual(one('fun f(): int = "mac#f"\n', "ATS008", path="src/os_posix/files_c.sats"), [])
        roots = "%{^\n#define ANTH_KERNEL_ARENA_IMPL 1\n#include \"core_runtime/kernel/kernel.cats\"\nANTH_KERNEL_ARENA_ROOTS()\n%}\n"
        self.assertEqual(one(roots, "ATS007", path="src/core_runtime/kernel/arena.dats"), [])
        self.assertIn("ATS007", one("%{^\nstatic int x;\n%}\n", path="src/core_runtime/kernel/arena.dats"))

    def test_escapes(self):
        for text in ("val x = $extfcall(int, \"f\")\n", "val () = while (true) ()\n",
                     "exception Oops of ()\n", "val x = $effmask_all(f())\n",
                     "val v = ptr0_get<int>(p)\n", "extern val errno: int\n",
                     "val k = $extval(int, \"K\")\n"):
            self.assertIn("ATS009", one(text), text)
        self.assertEqual(one('macdef K = $extval(int, "K")\n', "ATS009", path="src/gfx_gl/gl.sats"), [])

    def test_metrics(self):
        self.assertIn("ATS010", one("fun loop(n: int): int = if n > 0 then loop(n - 1) else 0\n"))
        self.assertEqual(one("fun loop{n:nat} .<n>. (n: int n): int = if n > 0 then loop(n - 1) else 0\n",
                             "ATS010"), [])
        group = ("fun even(n: int): bool = if n = 0 then true else odd(n - 1)\n"
                 "and odd(n: int): bool = if n = 0 then false else even(n - 1)\n")
        self.assertEqual(one(group, "ATS010").count("ATS010"), 2)
        self.assertEqual(one("fun f(n: int): int = g(n)\nfun g(n: int): int = n\n", "ATS010"), [])
        acyclic = "fun f(n: int): int = g(n)\nand g(n: int): int = n\n"
        self.assertEqual(one(acyclic, "ATS010"), [])
        declared = {"src/x/m.sats": "fun walk{n:nat} .<n>. (n: int n): int\n",
                    "src/x/m.dats": "implement walk(n) = if n > 0 then walk(n - 1) else 0\n"}
        self.assertNotIn("ATS010", [r for _, r in rules(declared, "ATS010")])
        exempt = CFG.nonterminating[0]
        body = f"fun {exempt['name']}(w: int): void = {exempt['name']}(w)\n"
        self.assertEqual(one(body, "ATS010", path=exempt["file"]), [])

    def test_payload_datatypes(self):
        self.assertIn("ATS012", one("datatype Res = Ok of int | Bad\n"))
        self.assertEqual(one("datatype Kind = A of () | B\n", "ATS012"), [])
        self.assertEqual(one("datavtype Res = Ok of int | Bad\n", "ATS012"), [])

    def test_raw_memory(self):
        self.assertIn("ATS013", one("val b = mem_byte(p, n, 0)\n"))
        self.assertEqual(one("val b = mem_byte(p, n, 0)\n", "ATS013", path="src/mem.dats"), [])

    def test_non_tail_recursion(self):
        body = "fun sum{n:nat} .<n>. (n: int n): int = if n = 0 then 0 else n + sum(n - 1)\n"
        self.assertIn("ATS014", one(body, "ATS014"))
        tail = "fun loop{n:nat} .<n>. (n: int n, acc: int): int = if n = 0 then acc else loop(n - 1, acc + n)\n"
        self.assertEqual(one(tail, "ATS014"), [])
        both = "fun all{n:nat} .<n>. (n: int n): bool = if n = 0 then true else ok(n) andalso all(n - 1)\n"
        self.assertEqual(one(both, "ATS014"), [])
        folded = ("fun take{n:nat} .<n>. (n: int n, xs: &L >> _): int = if n = 0 then 0 else case+ xs of\n"
                  "  | @C(x, rest) => let val r = take(n - 1, rest) prval () = fold@(xs) in r end\n")
        self.assertEqual(one(folded, "ATS014"), [])
        bound = "fun f{n:nat} .<n>. (n: int n): int = if n = 0 then 0 else let val r = f(n - 1) in r + 1 end\n"
        self.assertIn("ATS014", one(bound, "ATS014"))
        # The caller after a local fun in the same let is not a recursive call.
        local = ("fun g(n: int): int = let\n"
                 "  fun go{k:nat} .<k>. (k: int k, acc: int): int =\n"
                 "    if k = 0 then acc else go(k - 1, acc + 1)\n"
                 "  val r = go(5, 0)\n"
                 "in r + 1 end\n")
        self.assertEqual(one(local, "ATS014"), [])
        local_body = local.replace("go(k - 1, acc + 1)", "1 + go(k - 1, acc)")
        self.assertIn("ATS014", one(local_body, "ATS014"))
        # Listed bounded-depth recursion passes only in its own file.
        listed = CFG.bounded_recursion[0]
        tree = (f"fun {listed['names'][0]}{{n:nat}} .<n>. (n: int n): int =\n"
                f"  if n = 0 then 0 else 1 + {listed['names'][0]}(n - 1)\n")
        self.assertEqual(one(tree, "ATS014", path=listed["file"]), [])
        self.assertIn("ATS014", one(tree, "ATS014"))

    def test_recursion_past_column_0_in(self):
        # ATS010 / ATS014 read a top-level body past its column-0 `in` / `end`.
        past = ("fun f{n:nat} .<n>. (n: int n): int = let\n  val k = 1\nin\n"
                "  if n = 0 then 0 else k + f(n - 1)\nend\n")
        self.assertIn("ATS014", one(past, "ATS014"))
        self.assertIn("ATS010", one("fun f(n: int): int = let\n  val k = n\nin\n  f(k)\nend\n", "ATS010"))
        # A nested fun inside the body does not end it.
        nested = ("fun f{n:nat} .<n>. (n: int n): int = let\n  fun g(x: int): int = x\nin\n"
                  "  if n = 0 then 0 else g(1) + f(n - 1)\nend\n")
        self.assertIn("ATS014", one(nested, "ATS014"))
        # A mutual group whose cycle closes past a column-0 `in`.
        group = ("fun a{n:nat} .<n,0>. (n: int n): int = if n = 0 then 0 else 1 + b(n)\n"
                 "and b{n:pos} .<n,1>. (n: int n): int = let\n  val m = n - 1\nin\n  a(m)\nend\n")
        self.assertIn("ATS014", one(group, "ATS014"))
        # A local fun called after the enclosing column-0 `in` is called, not recursing.
        local = ("fun bytes(s: string): int = let\n"
                 "    fun copy{k:nat} .<k>. (left: int(k), i: int): void =\n"
                 "        if left = 0 then () else let\n            val () = touch(i)\n"
                 "        in\n            copy(left - 1, i + 1)\n        end\n"
                 "in\n    if n >= 0 then let\n        val () = copy(n, 0)\n    in\n        1\n    end else 0\nend\n")
        self.assertEqual(one(local, "ATS010", "ATS014"), [])
        # A column-0 `fn` after a `fun` is its caller, not part of its body.
        caller = ("fun f{n:nat} .<n>. (n: int n): int = if n = 0 then 0 else f(n - 1)\n"
                  "fn g(): int = 1 + f(3)\n")
        self.assertEqual(one(caller, "ATS010", "ATS014"), [])

    def test_ratchets(self):
        self.assertIn("ATS017", one("val n = airlock_nat(imax(0, x))\n", "ATS017"))
        self.assertEqual(one("val n = airlock_nat(x)\n", "ATS017"), [])
        self.assertIn("ATS018", one("val n = airlock_nat(x)\n", "ATS018"))
        self.assertEqual(one("fun airlock_nat(n: int): int\n", "ATS018"), [])
        self.assertIn("ATS019", one("val () = seen_int(w)\n", "ATS019"))
        self.assertEqual(one("(* width unused: only the side effect *)\nval () = seen_int(w)\n", "ATS019"), [])
        self.assertEqual(one("val () = seen_int(w) (* draw width unused *)\n", "ATS019"), [])
        sentinel = "(* The index, or ~1 when absent. *)\nfun find(b: !Buf): int\n"
        self.assertIn("ATS020", one(sentinel, "ATS020", path="src/x/x.sats"))
        typed = "(* The index, or ~1 when absent. *)\nfun find(b: !Buf): [r:int | r >= ~1] int(r)\n"
        self.assertEqual(one(typed, "ATS020", path="src/x/x.sats"), [])
        self.assertEqual(one(sentinel, "ATS020", path="src/x/private/x.sats"), [])
        neighbour = ("(* The index, or ~1 when absent. *)\nfun find(b: !Buf): [r:int | r >= ~1] int(r)\n"
                     "fun size(b: !Buf): int\n")
        self.assertEqual(one(neighbour, "ATS020", path="src/x/x.sats"), [])
        self.assertIn("ATS021", one("val w = imax(0, isub(a, b))\n", "ATS021"))
        self.assertEqual(one("(* clamp: a scroll past the top shows the first row *)\nval w = imax(0, s)\n", "ATS021"), [])
        self.assertEqual(one("val w = imax(0, s) (* clamp: off-screen width draws nothing *)\n", "ATS021"), [])
        self.assertEqual(one("val w = imax(1, s)\n", "ATS021"), [])
        self.assertIn("ATS022", one("fun width(b: !Buf): int\n", "ATS022", path="src/x/x.sats"))
        self.assertIn("ATS022", one("fun width(b: !Buf,\n  n: int): int\n", "ATS022", path="src/x/x.sats"))
        self.assertEqual(one("fun width(b: !Buf): [n:nat] int(n)\n", "ATS022", path="src/x/x.sats"), [])
        self.assertEqual(one("fun left(b: !Buf): ScreenX\n", "ATS022", path="src/x/x.sats"), [])
        self.assertEqual(one("fun fd(): int = \"mac#anth_fd\"\n", "ATS022", path="src/x/x.sats"), [])
        self.assertEqual(one("fun width(b: !Buf): int\n", "ATS022", path="src/x/private/x.sats"), [])

    def test_ignored_signals(self):
        # ATS036: per-module ratchet; a module with no frozen row stops at the first one.
        self.assertEqual(mods("val _ = parse(b)\n", "ATS036"), ["src/zz"])
        self.assertEqual(mods("(* width only: drawn below *)\nval _ = parse(b)\n", "ATS036"), [])
        self.assertEqual(mods("val n = nat_ix(x)\n", "ATS036"), ["src/zz"])
        self.assertEqual(mods("fun nat_ix(x: int): int\n", "ATS036"), [])
        arm = "val n = case+ r of | ~ParseRejected(e) => 0 | ~ParseOk(v) => v\n"
        self.assertEqual(mods(arm, "ATS036"), ["src/zz"])
        self.assertEqual(mods(arm.replace("ParseRejected", "ParseMissing"), "ATS036"), [])
        # A release function (*_free) answers () for an error constructor: nothing to release, not counted.
        free = "implement read_free(r) =\n    case+ r of\n    | ~ReadOk(b) => buf_free(b)\n    | ~ReadRejected(e) => ()\n"
        self.assertEqual(mods(free, "ATS036"), [])
        # Only the () arm of a release function: a value it answers still counts, and so does () outside one.
        self.assertEqual(mods(free.replace("=> ()", "=> false"), "ATS036"), ["src/zz"])
        # An answer that is the argument's index loses nothing; a dropped payload or a plain bool does.
        ready = "implement ready{b}(s): bool(b) =\n    case+ s of\n    | Ready() => true\n    | ReadOverflow() => false\n"
        self.assertEqual(mods(ready, "ATS036"), [])
        self.assertEqual(mods(ready.replace("ReadOverflow()", "~ReadFailed(_)"), "ATS036"), ["src/zz"])
        self.assertEqual(mods(ready.replace("bool(b)", "bool"), "ATS036"), ["src/zz"])
        self.assertEqual(mods(free.replace("read_free", "read_drop"), "ATS036"), ["src/zz"])
        self.assertEqual(mods(free + "fn other(r: R): void =\n    case+ r of\n    | ParseRejected(e) => ()\n",
                              "ATS036"), ["src/zz"])
        self.assertEqual(mods("val _ = parse(b)\n", "ATS036", path="tests/zz/a.dats"), [])
        self.assertEqual(mods("val n = nat_ix(x)\n", "ATS036", path="src/airlock.sats"), [])

    def test_pure_effect_calls(self):
        # ATS024: only in the pure core; the shell and the capability owners may log/count/draw.
        for call in ('val () = println!("x")\n', 'val () = log_warn_at("x", 1)\n', "val () = performance_note(1)\n",
                     "val () = glFlush()\n", 'val () = prerrln!("x")\n', "val r = ingress_reject(i)\n"):
            self.assertEqual(mods(call, "ATS024"), ["src/zz"], call)
        self.assertEqual(mods('val () = println!("x")\n', "ATS024", path="src/core_runtime/kernel/k.dats"), [])
        self.assertEqual(mods("val () = glFlush()\n", "ATS024", path="src/gfx_gl/r.dats"), [])
        self.assertEqual(mods('(* println!("x") *)\nval s = "log_warn(x)"\n', "ATS024"), [])
        self.assertEqual(mods("fun log_warn(s: string): void\nval n = print_count(1)\n", "ATS024"), [])
        # The debug probe: only performance_mark / _end / _here, only inside #ifdef ANTHRACITE_PHASE_PROBE
        # with no other branch, is not counted.
        probe = "#ifdef ANTHRACITE_PHASE_PROBE\n#then\nval t0 = performance_mark()\n#endif\n"
        end = "#ifdef ANTHRACITE_PHASE_PROBE\n#then\nval () = performance_mark_end(P, t0)\n#endif\n"
        self.assertEqual(mods(probe + "val x = 1\n" + end, "ATS024"), [])
        self.assertEqual(mods("val t0 = performance_mark()\n", "ATS024"), ["src/zz"])
        self.assertEqual(mods(probe.replace("performance_mark()", "performance_here(K)"), "ATS024"), [])
        self.assertEqual(mods("val n = performance_here(K)\n", "ATS024"), ["src/zz"])
        self.assertEqual(mods(probe.replace("performance_mark()", "performance_note(1, 1)"), "ATS024"), ["src/zz"])
        self.assertEqual(mods(probe.replace("ANTHRACITE_PHASE_PROBE", "OTHER_FLAG"), "ATS024"), ["src/zz"])
        self.assertEqual(mods(probe.replace("#endif", "#else\nval t0 = performance_mark()\n#endif"), "ATS024"),
                         ["src/zz"])
        self.assertEqual(mods(probe.replace("#then", '#then\nval () = println!("x")'), "ATS024"), ["src/zz"])

    def test_airlock_int_calls(self):
        self.assertEqual(mods("val n = airlock_int(x)\n", "ATS025"), ["src/zz"])
        self.assertEqual(mods("val n = airlock_int0(x)\nval p = airlock_pos(y)\n", "ATS025"), ["src/zz"])
        self.assertEqual(mods("val n = airlock_string(x)\n", "ATS025"), [])
        self.assertEqual(mods("fun airlock_int(x: int): int\n", "ATS025"), [])
        self.assertEqual(mods("val n = airlock_int(x)\n", "ATS025", path="src/airlock.sats"), [])

    def test_checked_narrowing(self):
        self.assertEqual(mods("val n = checked_nat(x)\n", "ATS026"), ["src/zz"])
        self.assertEqual(mods("val n = nat_ix(x)\n", "ATS026"), ["src/zz"])
        self.assertEqual(mods("val n = checked_add(x, y)\nfun checked_upto(x: int): int\n", "ATS026"), [])

    def test_untyped_local_sentinels(self):
        self.assertEqual(mods("fun find(b: !Buf): int = if ok(b) then 3 else ~1\n", "ATS027"), ["src/zz"])
        self.assertEqual(mods("fun find(b: !Buf): int =\n  case+ r of | A() => ~1 | B() => 2\n", "ATS027"), ["src/zz"])
        self.assertEqual(mods("var at: int = ~1\n", "ATS027"), ["src/zz"])
        typed = "fun find(b: !Buf): [r:int | r >= ~1] int(r) = if ok(b) then 3 else ~1\n"
        self.assertEqual(mods(typed, "ATS027"), [])
        self.assertEqual(mods("fun step(x: int): int = x + ~1\n", "ATS027"), [])
        self.assertEqual(mods("fun last(b: !Buf): bool = n = ~1\n", "ATS027"), [])
        self.assertEqual(mods("var at: int(0) = 0\n", "ATS027"), [])

    def test_untyped_local_sentinels_past_column_0_in(self):
        # A column-0 `in` / `end` of a top-level let does not end the body.
        past = "fun find(b: !Buf): int = let\n  val n = len(b)\nin\n  if n > 0 then 3 else ~1\nend\n"
        self.assertEqual(mods(past, "ATS027"), ["src/zz"])
        nested = ("fun find(b: !Buf): int = let\n  val n = len(b)\nin\n  let\n    val m = n + 1\n  in\n"
                  "    if m > 1 then m else ~1\n  end\nend\n")
        self.assertEqual(mods(nested, "ATS027"), ["src/zz"])
        # Each function counts once; a sibling that returns no sentinel adds nothing.
        two = past + "\nfun other(b: !Buf): int = let\n  val n = len(b)\nin\n  n\nend\n"
        self.assertEqual(mods(two, "ATS027"), ["src/zz"])
        # Commented-out and quoted sentinels past the `in` are not sentinels.
        commented = "fun find(b: !Buf): int = let\n  val n = 1\nin\n  (* else ~1 *) n\nend\n"
        self.assertEqual(mods(commented, "ATS027"), [])
        quoted = 'fun find(b: !Buf): int = let\n  val n = 1\nin\n  (puts("then ~1"); n)\nend\n'
        self.assertEqual(mods(quoted, "ATS027"), [])
        # A typed return, or ~1 used as an operand, past the `in` is not counted either.
        typed = "fun find(b: !Buf): [r:int | r >= ~1] int(r) = let\n  val n = 1\nin\n  if n > 0 then n else ~1\nend\n"
        self.assertEqual(mods(typed, "ATS027"), [])
        arith = "fun step(x: int): int = let\n  val n = 1\nin\n  if x > 0 then n else ~1 + n\nend\n"
        self.assertEqual(mods(arith, "ATS027"), [])
        # The body still stops at the next top-level declaration.
        stops = "fun a(x: int): int = let\n  val n = 1\nin\n  n\nend\n\nfun b(x: int): bool = if x > 0 then true else ~1 = x\n"
        self.assertEqual(mods(stops, "ATS027"), [])

    def test_found_records(self):
        self.assertEqual(mods("typedef Hit = @{found = bool, at = int}\n", "ATS028"), ["src/zz"])
        self.assertEqual(mods("val h = @{found = false, at = 0}\n", "ATS028"), ["src/zz"])
        self.assertEqual(mods("val h = @(false, 0)\n", "ATS028"), ["src/zz"])
        self.assertEqual(mods("typedef Hit(b:bool) = @{found = bool(b), at = int}\n", "ATS028"), [])
        self.assertEqual(mods("val h = @{found = true, at = 3}\nval p = @(true, 0)\n", "ATS028"), [])

    def test_found_records_count_only_untyped_values(self):
        # The "not found" value counts only when its record type has a plain-bool flag.
        indexed = "typedef HitOf(n:int) = [b:bool][i:int | (b && i < n) || (~b && i == 0)] @{found = bool(b), at = int(i)}\n"
        self.assertEqual(found_count({"src/zz/a.dats": indexed + "fun miss(): HitOf(3) = @{found = false, at = 0}\n"}), 0)
        face = {"src/zz/t.sats": indexed + "fun miss(): HitOf(3)\n",
                "src/zz/a.dats": "implement miss() = if true then @{found = false, at = 0} else @{found = false, at = 0}\n"}
        self.assertEqual(found_count(face), 0)
        inline = "fun miss(): @{found = bool, at = int} = @{found = false, at = 0}\n"
        self.assertEqual(found_count({"src/zz/a.dats": inline}), 1)
        plain = "typedef Hit = @{found = bool, at = int}\nfun miss(): Hit = @{found = false, at = 0}\n"
        self.assertEqual(found_count({"src/zz/a.dats": plain}), 2)
        # A macro has no result type: its fields decide. A plain-bool record with the same fields counts it.
        self.assertEqual(found_count({"src/zz/a.dats": indexed + "macdef MISS = @{found = false, at = 0}\n"}), 0)
        self.assertEqual(found_count({"src/zz/a.dats": plain + "macdef MISS = @{found = false, at = 0}\n"}), 3)
        # The fields of a plain record elsewhere do not count a value whose own type is indexed.
        mixed = {"src/zz/t.sats": "typedef Hit = @{found = bool, at = int}\n",
                 "src/zz/a.dats": indexed + "fun miss(): HitOf(3) = @{found = false, at = 0}\n"}
        self.assertEqual(found_count(mixed), 1)

    def test_prelude_arrays(self):
        # ATS037: typed array storage goes through mem_array_*; element access stays free.
        self.assertIn("ATS037", one("val A = arrayptr_make_elt<int>(n, 0)\n", "ATS037"))
        self.assertIn("ATS037", one("val () = arrayptr_free(A)\n", "ATS037"))
        self.assertIn("ATS037", one("val A = arrayptr_make_intrange(0, n)\n", "ATS037", path="tests/x/t.dats"))
        self.assertIn("ATS037", one("val p = arrayptr_encode(pf | p)\n", "ATS037", path="src/x/s.hats"))
        access = ("val x = arrayptr_get_at<int>(A, i)\nval () = arrayptr_set_at<int>(A, i, x)\n"
                  "val y = arrayptr_get_at_gint(A, i)\nval () = arrayptr_set_at_gint(A, i, y)\n")
        self.assertEqual(one(access, "ATS037"), [])
        self.assertEqual(one("fun f{l:addr}(A: !arrayptr(int, l, 3)): void\n", "ATS037"), [])
        self.assertEqual(one("val A = arrayptr_make_elt<int>(n, 0)\n", "ATS037", path="src/mem_array.hats"), [])
        self.assertEqual(one("val () = arrayptr_free(A)\n", "ATS037", path="src/mem.dats"), [])
        self.assertEqual(one("(* arrayptr_free(A) *)\nval s = \"arrayptr_free(A)\"\n", "ATS037"), [])

    def test_flag_params(self):
        self.assertEqual(mods("fun draw(b: !Buf, bold: bool): int = if bold then 1 else 2\n", "ATS029"), ["src/zz"])
        self.assertEqual(mods("fun draw(bold: bool): int = if ~bold then 1 else 2\n", "ATS029"), ["src/zz"])
        self.assertEqual(mods("fun draw(bold: bool): int = case+ bold of | true => 1 | false => 2\n", "ATS029"),
                         ["src/zz"])
        self.assertEqual(mods("fun draw(bold: bool): int = if bold andalso x > 0 then 1 else 2\n", "ATS029"), [])
        self.assertEqual(mods("fun draw{b:bool}(bold: bool(b)): int = if bold then 1 else 2\n", "ATS029"), [])
        self.assertEqual(mods("fun keep(bold: bool): bool = bold\n", "ATS029"), [])
        # A conversion into one of two empty constructors is data, not a choice; a call in an arm is one.
        self.assertEqual(mods("fun weight_of(bold: bool): Weight = if bold then Heavy else Light\n", "ATS029"), [])
        self.assertEqual(mods("fun draw(bold: bool): Drawn = if bold then Heavy(ink()) else Light\n", "ATS029"),
                         ["src/zz"])
        # A column-0 `in` of a top-level let does not end the body.
        self.assertEqual(mods("fun draw(bold: bool): int = let\n  val x = 1\nin\n  if bold then x else 2\nend\n",
                              "ATS029"), ["src/zz"])

    def flag_count(self, files: dict) -> dict:
        gate.check(files, CFG, {"ATS029"})
        return dict(gate.COUNTS["flag_params"])

    def test_flag_params_declared_in_a_face(self):
        # ATS029, declared half: the .sats types the parameter, the implement branches on it.
        face = {"src/zz/a.sats": "fun has(b: !Buf, off: int, s: string, ci: bool): bool\n"}
        branch = "implement has(b, off, s, ci) = let\n  val n = 1\nin\n  if ci then n > 0 else n > 1\nend\n"
        self.assertEqual(self.flag_count({**face, "src/zz/a.dats": branch}), {"src/zz": 1})
        cased = "implement has(b, off, s, ci) = case+ ci of | true => true | false => false\n"
        self.assertEqual(self.flag_count({**face, "src/zz/private/p.hats": cased}), {"src/zz": 1})
        # Passing the flag on, or reading it in a compound condition, is not a branch.
        self.assertEqual(self.flag_count({**face, "src/zz/a.dats": "implement has(b, off, s, ci) = go(ci)\n"}), {})
        both = "implement has(b, off, s, ci) = if ci andalso off > 0 then true else false\n"
        self.assertEqual(self.flag_count({**face, "src/zz/a.dats": both}), {})
        # Positions come from the declaration: a bool return, an indexed bool(b), a static {b:bool}
        # and a commented-out declaration are not flag parameters.
        for decl in ("fun has(b: !Buf, off: int, s: string, ci: int): bool\n",
                     "fun has{c:bool}(b: !Buf, off: int, s: string, ci: bool(c)): bool\n",
                     "(* fun has(b: !Buf, off: int, s: string, ci: bool): bool *)\n"):
            self.assertEqual(self.flag_count({"src/zz/a.sats": decl, "src/zz/a.dats": branch}), {}, decl)
        # Proof arguments before `|` do not shift the positions.
        proof = {"src/zz/a.sats": "fun has(pf: !P | b: !Buf, ci: bool): bool\n",
                 "src/zz/a.dats": "implement has(pf | b, ci) = if ci then true else false\n"}
        self.assertEqual(self.flag_count(proof), {"src/zz": 1})
        # An implement outside the declaring module (another face's namesake) is not matched.
        self.assertEqual(self.flag_count({**face, "src/yy/a.dats": branch}), {})
        # A different arity is another function of the same name.
        self.assertEqual(self.flag_count({**face, "src/zz/a.dats": "implement has(b, ci) = if ci then 1 else 2\n"}), {})

    def test_flag_params_count_once(self):
        face = {"src/zz/a.sats": "fun{} pick(on: bool): int\n"}
        # Two implements (template instances) of one declaration: one count.
        two = "implement{} pick(on) = if on then 1 else 2\nimplement pick<>(on) = if on then 3 else 4\n"
        self.assertEqual(self.flag_count({**face, "src/zz/a.dats": two}), {"src/zz": 1})
        # An implement that types the parameter itself is counted by its own header only.
        typed = "implement{} pick(on: bool) = if on then 1 else 2\n"
        self.assertEqual(self.flag_count({**face, "src/zz/a.dats": typed}), {"src/zz": 1})
        # extern fun beside its implement is a declaration too.
        ext = "extern fun pick(on: bool): int\nimplement pick(on) = if ~on then 1 else 2\n"
        self.assertEqual(self.flag_count({"src/zz/a.dats": ext}), {"src/zz": 1})

    def test_fuel_functions(self):
        self.assertEqual(mods("fun walk(i: int, fuel: int): int = if fuel <= 0 then i else walk(i + 1, fuel - 1)\n",
                              "ATS030"), ["src/zz"])
        self.assertEqual(mods("fun walk{f:nat} .<f>. (i: int, f: int(f)): int = i\n", "ATS030"), [])
        self.assertEqual(mods("fun walk{fuel:nat} .<fuel>. (i: int): int = i\n", "ATS030"), ["src/zz"])
        self.assertEqual(mods("val refuel_count = 3\n", "ATS030"), [])

    def test_capacity_branches(self):
        self.assertEqual(mods("val r = if i < bufn_capacity(b) then 1 else 0\n", "ATS031"), ["src/zz"])
        self.assertEqual(mods("val ok = buf_set_len_checked(b, n)\n", "ATS031"), ["src/zz"])
        self.assertEqual(mods("val c = bufn_capacity(b)\n", "ATS031"), [])

    def test_plain_arith_calls(self):
        self.assertEqual(mods("val n = iadd(a, b)\n", "ATS032"), ["src/zz"])
        self.assertEqual(mods("val n = a + b\nfun iadd(a: int, b: int): int = a + b\n", "ATS032"), [])

    def test_int_kind_uses(self):
        kinds = {"src/foundation/int_kinds.sats": "typedef ScreenX = int\ntypedef StoredWord = int\n"}
        found = gate.check({**kinds, "src/zz/a.sats": "fun left(): ScreenX\n"}, CFG, {"ATS033"})
        self.assertEqual(sorted({v.path for v in found}), ["src/zz"])
        found = gate.check({**kinds, "src/zz/a.sats": "fun left(): [x:int] int(x)\n"}, CFG, {"ATS033"})
        self.assertEqual(sorted({v.path for v in found}), [])

    def test_range_copies(self):
        self.assertEqual(mods("val () = buf_copy_range(d, 0, s, 0, n)\n", "ATS034"), ["src/zz"])
        self.assertEqual(mods("fun buf_copy_range(d: !Buf, n: int): void\nval () = bufn_copy(d, s)\n", "ATS034"), [])

    def test_unannotated_effects(self):
        # ATS038: a pure-core declaration without an effect annotation (none, or no result type).
        for bare in ("fun f(x: int): int = x\n", "fn f(x: int) = x\n", "extern fun f(x: int): int\n",
                     "fun f{n:nat}(\n    x: int(n)\n): int(n) =\n    x\n", "fun{a:t@ype} f(x: a): a = x\n",
                     "implement g() = let\n    fn h(x: int): int = x\nin\n    h(1)\nend\n"):
            self.assertEqual(mods(bare, "ATS038"), ["src/zz"], bare)
        self.assertEqual(mods('fun c(x: int): int = "mac#c"\nfun d(): void\n', "ATS038", path="src/zz/a.sats"),
                         ["src/zz"])
        # :<> and named effects are annotations; implement, proofs and lambdas are not declarations here.
        for ok in ("fun f(x: int):<> int = x\n", "fn f(x: int):<!wrt> void = ()\n",
                   "fun f{n:nat}(\n    x: int(n)\n):<> int(n) =\n    x\n", "implement f(x) = x\n",
                   "prfn lemma(): void = ()\n", "fun g(f: int -<cloref1> int):<> int = f(0)\n",
                   "val k = lam (x: int): int => x\n", "fun f(x: int)\n:<> int = x\n"):
            self.assertEqual(mods(ok, "ATS038"), [], ok)
        self.assertEqual(mods('fun c(x: int):<> int = "mac#c"\nfun d():<> void\n', "ATS038",
                              path="src/zz/a.sats"), [])
        # Only the pure core: the shell and the capability owners have effects by design.
        self.assertEqual(mods("fun f(x: int): int = x\n", "ATS038", path="src/core_runtime/kernel/k.dats"), [])
        self.assertEqual(mods("fun f(x: int): int = x\n", "ATS038", path="src/m.dats"), [])

    def test_plain_int_decls(self):
        def count(text, path="src/zz/a.dats"):
            return len(gate.plain_int_sites(gate.lex(path, text)))
        # ATS039: parameters, results, fields, constructor arguments and type arguments of declared types.
        for text, n in (("fun f(x: int, y: &int >> _):<> int = x\n", 4 - 1),
                        ("fn f(\n    a: !Buf,\n    x: int\n):<!wrt> void = g(a, x)\n", 1),
                        ("extern fun f(x: I32):<> void\n", 1),
                        ("typedef R = @{\n    x = int,\n    y = Nat\n}\n", 1),
                        ("datavtype T =\n    | A of (int, string)\n    | B of ()\n", 1),
                        ("typedef Rows = arrayptr(int, 4)\n", 1),
                        ("fun f(x: Option_vt(int)):<> @(int, bool) = g(x)\n", 2)):
            self.assertEqual(count(text), n, text)
        self.assertEqual(count("fun f(x: int):<> void\n", "src/zz/a.sats"), 1)
        self.assertEqual(mods("fun f(x: int):<> void = ()\n", "ATS039"), ["src/zz"])
        # Indexed and range types, static quantifiers, index sorts, proofs, implements, locals and C bindings.
        for ok in ("fun f{n,k:int | k < n}(x: int(n), y: int k):<> [r:int | r <= n] int(r) = x\n",
                   "typedef Pos(n:int) = [k:int | ~1 <= k; k < n] int(k)\n",
                   "datavtype D(m:int, n:int) =\n    | {i:int} A(m, n) of (int(i))\n",
                   "fun f(d: &int? >> int(w)):<> #[w:int | w > 0] void\n".replace("&int? >> ", "&Nat? >> "),
                   "prfun lemma{a:int}(x: int): void\n", "implement f(x: int): int = x\n",
                   "implement g() = let\n    val x: int = 1\nin\n    x\nend\n",
                   'fun c(x: int):<> int = "mac#c"\n', "fun f(x: Nat, printed: uint):<> void = ()\n"):
            self.assertEqual(count(ok), 0, ok)
        self.assertEqual(mods("fun f(x: int):<> void = ()\n", "ATS039", path="src/airlock.sats"), [])
        # A declaration no call can satisfy refuses plain ints; one with a satisfiable guard takes them.
        self.assertEqual(mods("fun f{z:int | z < 0; z > 0}(x: int):<> int = x\n", "ATS039"), [])
        self.assertEqual(mods("fun f{z:int | z < 0; z > 0}(x: int):<> int\n", "ATS039"), [])
        self.assertEqual(mods("fun f{z:int | z < 0; z > ~9}(x: int):<> int = x\n", "ATS039"), ["src/zz"])

    def test_dir_ratchet_lowering_is_required(self):
        # A frozen module whose count fell must lower its row (the table equals the tree).
        frozen = dict(CFG.dir_ratchets["ignored_signals"])
        mod, n = next(iter(frozen.items()))
        found = gate.check({f"{mod}/zz_probe.dats": "val x = 1\n"}, CFG, {"ATS036"})
        self.assertTrue(any(v.path == mod and ("lower" in v.message or "delete" in v.message) for v in found))
        self.assertEqual(n, frozen[mod])

    def test_zero_rows_are_deleted(self):
        # Stop at 0: a ratchet row that holds 0 is refused (it is deleted, and the module is locked).
        toml = gate.CONFIG.read_text().replace("[flag_params]\n", '[flag_params]\n"src/zz" = 0\n', 1)
        toml = toml.replace("[silent_clamps]\n", '[silent_clamps]\n"src/zz/a.dats" = 0\n', 1)
        cfg = gate.Config.loads(toml)
        self.assertEqual(sorted(gate.zero_rows(cfg)), [("flag_params", "ATS029", "src/zz"),
                                                      ("silent_clamps", "ATS017", "src/zz/a.dats")])
        found = gate.check({"src/zz/a.dats": "val x = 1\n"}, cfg, {"ATS029", "ATS017"})
        self.assertTrue(any("reached 0" in v.message for v in found))
        self.assertEqual(gate.zero_rows(CFG), [])

    def test_narrowing_report(self):
        # --list-narrowing: conversions into int in src/ (ATS calls and C casts); a report, not a count.
        files = {"src/zz/a.dats": "val n = sz2i(string1_length(s))\nval m = int_of_llint(x)\n"
                                  "(* g0uint2int_size_int(z) *)\nfun sz2i(x: size_t): int\n"
                                  "val u = g0uint2int_uint_int(w)\nval l = airlock_i32(v)\n",
                 "src/zz/a.cats": "static inline int f(long v) { return (int)v; }\n/* (int)x */\n"
                                  "_Static_assert(sizeof(int) == (int)4, \"x\");\n",
                 "tests/zz/t.dats": "val n = sz2i(k)\n"}
        kinds = [(p, line, kind) for p, line, kind, _ in gate.narrowing_sites(files)]
        self.assertEqual(kinds, [("src/zz/a.cats", 1, "C cast to int"), ("src/zz/a.dats", 1, "size_t->int"),
                                 ("src/zz/a.dats", 2, "llint->int (proven)"), ("src/zz/a.dats", 5, "uint->int"),
                                 ("src/zz/a.dats", 6, "lint/llint->int")])

    def test_dynamic_offsets(self):
        self.assertIn("ATS015", one("val v = buf_get(b, i)\n", "ATS015"))
        self.assertEqual(one("val v = bufn_get(b, i)\n", "ATS015"), [])

    def test_c_sources(self):
        self.assertIn("ATS011", [r for _, r in rules({"src/x/new.cats": "int f(void){return 1;}\n"}, "ATS011")])
        loop = {"src/airlock.cats": "void f(void){ for(;;){} }\n"}
        self.assertIn("ATS011", [r for _, r in rules(loop, "ATS011")])
        for path, loops in CFG.legacy_c_loops.items():
            grown = {path: "while(1){}\n" * (loops + 1)}
            self.assertIn("ATS011", [r for _, r in rules(grown, "ATS011")], path)


@contextlib.contextmanager
def temp_index(blobs: dict, from_head: bool = False):
    """A throw-away copy of the index with blobs staged (the real index is untouched); from_head
    starts it from HEAD's tree instead of the real index (staged work does not leak in). A blob of
    None takes the file out."""
    with tempfile.TemporaryDirectory() as tmp:
        index = os.path.join(tmp, "index")
        real = subprocess.check_output(["git", "rev-parse", "--git-path", "index"], cwd=gate.ROOT, text=True).strip()
        with open(os.path.join(gate.ROOT, real), "rb") as f, open(index, "wb") as g:
            g.write(f.read())
        old = os.environ.get("GIT_INDEX_FILE")
        os.environ["GIT_INDEX_FILE"] = index
        try:
            if from_head:
                subprocess.run(["git", "read-tree", "HEAD"], cwd=gate.ROOT, check=True)
            for path, text in blobs.items():
                if text is None:
                    subprocess.run(["git", "update-index", "--force-remove", path], cwd=gate.ROOT, check=True)
                    continue
                sha = subprocess.run(["git", "hash-object", "-w", "--stdin"], cwd=gate.ROOT, input=text.encode(),
                                     capture_output=True, check=True).stdout.decode().strip()
                subprocess.run(["git", "update-index", "--add", "--cacheinfo", f"100644,{sha},{path}"],
                               cwd=gate.ROOT, check=True)
            yield
        finally:
            if old is None:
                os.environ.pop("GIT_INDEX_FILE", None)
            else:
                os.environ["GIT_INDEX_FILE"] = old


def staged_ats035(blobs: dict, from_head: bool = False) -> str:
    with temp_index(blobs, from_head):
        report = gate.Report({"ATS035"})
        gate.rule_table_growth(report)
    return "\n".join(v.render() for v in report.items)


class TableGrowth(unittest.TestCase):
    """ATS035: exception and ratchet tables only shrink against HEAD."""

    def test_growth_shapes(self):
        g = gate.table_growth
        self.assertEqual(g({"a": 3}, {"a": 2}, ""), [])
        self.assertEqual(g({"a": 3}, {}, ""), [])
        self.assertTrue(g({"a": 3}, {"a": 4}, ""))
        self.assertTrue(g({"a": 3}, {"a": 3, "b": 1}, ""))
        self.assertEqual(g({"files": ["x", "y"]}, {"files": ["y"]}, ""), [])
        self.assertTrue(g({"files": ["x"]}, {"files": ["x", "z"]}, ""))
        self.assertTrue(g({"o": "src/a.dats"}, {"o": "src/b.dats"}, ""))
        listed = [{"file": "f", "names": ["a", "b"], "reason": "r", "bound": "4"}]
        self.assertEqual(g(listed, [{"file": "f", "names": ["a"], "reason": "reworded", "bound": "3"}], ""), [])
        self.assertTrue(g(listed, [{"file": "f", "names": ["a", "c"], "reason": "r"}], ""))
        self.assertTrue(g(listed, listed + [{"file": "g", "names": ["x"], "reason": "r"}], ""))

    def test_tcb_is_frozen(self):
        tcb = gate.TCB
        head = subprocess.check_output(["git", "show", f"HEAD:{tcb}"], cwd=gate.ROOT, text=True)
        extra = head + '\n[[assumption]]\nname = "zz_new_trust"\nwhat = "w"\nwhere = []\nchecked_by = "c"\n'
        self.assertIn("trusted base is frozen", staged_ats035({tcb: extra}))
        self.assertIn("trusted base is frozen", staged_ats035({tcb: head.replace('"liveness"', '"live"')}))
        self.assertIn("listed twice", staged_ats035({tcb: head + head[head.index("[[assumption]]"):]}))
        first = head.index("[[assumption]]")
        second = head.index("[[assumption]]", first + 1)
        self.assertEqual(staged_ats035({tcb: head[:first] + head[second:]}), "")
        self.assertEqual(staged_ats035({tcb: head.replace("gcc compiles", "gcc builds")}), "")

    def test_staged_table_growth_blocks_and_shrink_passes(self):
        path = "tools/lint/ats_purity.toml"
        head = subprocess.check_output(["git", "show", f"HEAD:{path}"], cwd=gate.ROOT, text=True)
        frozen, count = re.search(r'\[legacy_c_loops\]\n("[^"]+") = (\d+)', head).groups()
        grown = head.replace(f"{frozen} = {count}", f"{frozen} = {int(count) + 1}")
        self.assertIn("ATS035", staged_ats035({path: grown}))
        listed = head + '\n[[nonterminating]]\nfile = "src/x.dats"\nname = "spin"\nreason = "r"\n'
        self.assertIn("ATS035", staged_ats035({path: listed}))
        self.assertIn("not a ratchet table", staged_ats035({path: head + '\n[made_up]\n"src" = 1\n'}))
        shrunk = head.replace(f"{frozen} = {count}", f"{frozen} = {int(count) - 1}").replace("Spin-waits", "Spins")
        self.assertEqual(staged_ats035({path: shrunk}), "")
        self.assertIn("does not parse", staged_ats035({path: head + "[assume]\n"}))
        ingress = "tools/lint/ingress.toml"
        itext = subprocess.check_output(["git", "show", f"HEAD:{ingress}"], cwd=gate.ROOT, text=True)
        row = itext + '"src/data/d.dats" = ["src/os/files.sats"]\n'
        self.assertIn("ATS035", staged_ats035({ingress: row}))


def mods(text: str, rule: str, path: str = "src/zz/a.dats") -> list:
    """Modules a per-module ratchet reports for one file alone (no frozen row for src/zz)."""
    return sorted({v.path for v in gate.check({path: text}, CFG, {rule})})


def found_count(files: dict) -> int:
    """ATS028's count for module src/zz over the given files."""
    gate.check(files, CFG, {"ATS028"})
    return gate.COUNTS["found_records"].get("src/zz", 0)


class TableBootstrap(unittest.TestCase):
    """ATS035: a new ratchet table is accepted only with its rule code and at the real count."""

    TABLE = "zz_probe_table"

    def staged(self, rows: str, tool_mentions: bool) -> str:
        toml = "tools/lint/ats_purity.toml"
        tool = "tools/lint/ats_purity.py"
        head = subprocess.check_output(["git", "show", f"HEAD:{toml}"], cwd=gate.ROOT, text=True)
        code = subprocess.check_output(["git", "show", f"HEAD:{tool}"], cwd=gate.ROOT, text=True)
        blobs = {toml: head + f"\n[{self.TABLE}]\n{rows}"}
        if tool_mentions:
            blobs[tool] = code + f"# {self.TABLE}\n"
        real = gate.new_table_counts
        gate.new_table_counts = lambda t: (tool, {"src/zz": 2}) if t == self.TABLE else real(t)
        try:
            return staged_ats035(blobs)
        finally:
            gate.new_table_counts = real

    def test_new_table_at_the_real_count_with_its_rule_is_accepted(self):
        self.assertEqual(self.staged('"src/zz" = 2\n', True), "")

    def test_new_table_above_the_real_count_is_refused(self):
        self.assertIn("must equal the real staged count", self.staged('"src/zz" = 3\n', True))
        self.assertIn("must equal the real staged count", self.staged('"src/zz" = 2\n"src/yy" = 1\n', True))

    def test_new_table_without_its_rule_code_is_refused(self):
        self.assertIn("does not define", self.staged('"src/zz" = 2\n', False))


class TableRefreeze(unittest.TestCase):
    """ATS035: an existing ratchet table moves up only with its rule code, over HEAD's ATS tree,
    to the real count."""

    TOML = "tools/lint/ats_purity.toml"
    TOOL = "tools/lint/ats_purity.py"
    TABLE = "ignored_signals"

    def head(self, path: str) -> str:
        return subprocess.check_output(["git", "show", f"HEAD:{path}"], cwd=gate.ROOT, text=True)

    def staged(self, row: int, real: int, tool_changes: bool, extra: dict = None, key: str = None) -> str:
        """The table with one row raised by row over HEAD's value (key: a row HEAD holds above 0, or
        a new one at row) and real the counter's value for it."""
        head = self.head(self.TOML)
        frozen = dict(tomllib.loads(head)[self.TABLE])
        key = key or next(k for k, n in sorted(frozen.items()) if n > 0)
        base = frozen.get(key, 0)
        table = {**frozen, key: base + row}
        start = head.index(f"[{self.TABLE}]\n")
        end = head.find("\n[", start + 1)
        rows = "".join(f'"{k}" = {n}\n' for k, n in sorted(table.items()))
        blobs = {self.TOML: head[:start] + f"[{self.TABLE}]\n" + rows + head[end:], **(extra or {})}
        if tool_changes:
            blobs[self.TOOL] = self.head(self.TOOL) + "# counts more\n"
        before = gate.new_table_counts
        gate.new_table_counts = lambda t: (self.TOOL, {**frozen, key: base + real}) if t == self.TABLE else before(t)
        try:
            return staged_ats035(blobs, from_head=True)
        finally:
            gate.new_table_counts = before

    def test_rule_change_over_heads_tree_at_the_real_count_is_accepted(self):
        self.assertEqual(self.staged(2, 2, True), "")

    def test_refreeze_without_rule_change_is_refused(self):
        self.assertIn("is unchanged", self.staged(2, 2, False))

    def test_refreeze_above_the_real_count_is_refused(self):
        self.assertIn("must equal the real staged count", self.staged(3, 2, True))

    def test_refreeze_cannot_bring_back_a_row_at_0(self):
        # Stop at 0: a module HEAD does not hold (it reached 0) is locked, even with the rule's code.
        self.assertIn("is locked", self.staged(2, 2, True, key="src/zz"))

    def test_refreeze_with_ats_source_changes_is_refused(self):
        src = {"src/zz/new_probe.dats": "val x = 1\n"}
        self.assertIn("also changes ATS source", self.staged(2, 2, True, src))

    def test_exception_lists_never_refreeze(self):
        listed = self.head(self.TOML) + '\n[[nonterminating]]\nfile = "src/x.dats"\nname = "spin"\nreason = "r"\n'
        out = staged_ats035({self.TOML: listed, self.TOOL: self.head(self.TOOL) + "# x\n"}, from_head=True)
        self.assertIn("not a ratchet table", out)

    def test_other_gate_tables_never_refreeze(self):
        ingress = "tools/lint/ingress.toml"
        row = self.head(ingress) + '"src/data/d.dats" = ["src/os/files.sats"]\n'
        out = staged_ats035({ingress: row, self.TOOL: self.head(self.TOOL) + "# x\n"}, from_head=True)
        self.assertIn("ATS035", out)


class BoundaryMove(unittest.TestCase):
    """ATS035: a listed C file that is split or renamed takes its row along; the boundary does not grow."""

    TOML = "tools/lint/ats_purity.toml"
    NEW = "src/zz/moved.cats"

    def setUp(self):
        self.head = subprocess.check_output(["git", "show", f"HEAD:{self.TOML}"], cwd=gate.ROOT, text=True)
        self.table = tomllib.loads(self.head)
        self.old = next(f for f in self.table["legacy_c_loops"] if f.endswith(".cats"))
        self.text = gate.git_show(f"HEAD:{self.old}")
        self.moved = self.head.replace(f'"{self.old}"', f'"{self.NEW}"')

    def staged(self, blobs: dict) -> str:
        return staged_ats035({self.TOML: self.moved, self.old: None, self.NEW: self.text, **blobs}, from_head=True)

    def test_a_renamed_file_is_accepted(self):
        self.assertEqual(self.staged({}), "")

    def test_a_split_file_is_accepted(self):
        toml = self.moved.replace(f'  "{self.NEW}",\n', f'  "{self.NEW}",\n  "src/zz/rest.cats",\n')
        self.assertIn("rest.cats", toml)
        lines = self.text.split("\n")
        # The cut is not inside a comment.
        heads = ("\n".join(lines[:i]) for i in range(len(lines) // 2, len(lines) + 1))
        first = next(h for h in heads if h.count("/*") == h.count("*/"))
        rest = "#ifndef REST\n#define REST\n#include <stdio.h>\n" + self.text[len(first):] + "\n#endif\n"
        self.assertEqual(self.staged({self.TOML: toml, self.NEW: first, "src/zz/rest.cats": rest}), "")

    def test_a_move_takes_nothing_new_along(self):
        self.assertIn("lines of C", self.staged({self.NEW: self.text + "\nstatic int zz_more;\n"}))
        self.assertIn("lines of C", self.staged({self.NEW: self.text + "\n#define ZZ(x) ((x) + 1)\n"}))
        face = next(f for f in self.table["boundary"]["files"] if f.endswith("_c.sats") or f.endswith("mem.sats"))
        more = gate.git_show(f"HEAD:{face}") + 'fun zz_probe(): void = "mac#zz_probe"\n'
        self.assertIn("names bound to C", self.staged({face: more}))
        count = self.table["legacy_c_loops"][self.old]
        self.assertIn("C loops", self.staged({self.TOML: self.moved.replace(
            f'"{self.NEW}" = {count}', f'"{self.NEW}" = {count + 1}')}))

    def test_without_a_file_that_left_nothing_moved(self):
        self.assertIn("nothing moved", self.staged({self.old: self.text}))

    def test_a_new_row_names_a_new_file(self):
        self.assertIn("not a new file", self.staged({self.NEW: None}))
        listed = {f for t in ("boundary", "c_sources") for f in self.table[t]["files"]}
        known = next(f for f in subprocess.check_output(["git", "ls-tree", "-r", "--name-only", "HEAD", "src"],
                                                        cwd=gate.ROOT, text=True).split() if f not in listed)
        toml = self.moved.replace(f'  "{self.NEW}",\n', f'  "{self.NEW}",\n  "{known}",\n', 1)
        self.assertIn("not a new file", self.staged({self.TOML: toml}))

    def test_other_lists_do_not_move(self):
        spin = '\n[[nonterminating]]\nfile = "src/zz/a.dats"\nname = "spin"\nreason = "r"\n'
        self.assertIn("not a ratchet table", self.staged({self.TOML: self.moved + spin}))


class BackendBoundary(unittest.TestCase):
    """ATS035: a backend directory without a C boundary gets its first files, declarations alone."""

    TOML = "tools/lint/ats_purity.toml"
    CALLS = "tools/lint/os_calls.toml"
    HOME = "src/surf_zz"         # a backend no build has
    NEW = HOME + "/zz_socket.sats"
    TEXT = ('%{#\n#include <sys/socket.h>\n#include "zz.h"\n/* a word\n   more */\n%}\n(* Sockets. "mac#nobody" *)\n'
            'macdef AF_UNIX = $extval(int, "AF_UNIX")\n'
            'stacst none: addr\nmacdef NONE = $extval(ptr(none), "MAP_FAILED")\n'
            'typedef Room = $extype_struct "struct { struct cmsghdr h; int fd[28]; }" of { h = int }\n'
            'fun os_zz_socket(domain: int):<!wrt> int = "mac#zz_socket"\nfun close(fd: int):<!wrt> int = "mac#"\n')

    def setUp(self):
        def head(path):
            return subprocess.check_output(["git", "show", f"HEAD:{path}"], cwd=gate.ROOT, text=True)
        self.head, self.calls = head(self.TOML), head(self.CALLS)
        self.row = self.calls.replace("[posix]\n", '[posix]\nzz_socket = "XSH"\n')
        known = mock.patch.dict(gate.modules.BACKENDS, {self.HOME: ("src/gfx",)})
        known.start()
        self.addCleanup(known.stop)

    def listing(self, *names, toml=None):
        rows = "".join(f'  "{name}",\n' for name in names)
        return (toml or self.head).replace('  "src/airlock.sats",\n', '  "src/airlock.sats",\n' + rows, 1)

    def staged(self, text=TEXT, blobs=()) -> str:
        return staged_ats035({self.TOML: self.listing(self.NEW), self.CALLS: self.row, self.NEW: text, **dict(blobs)},
                             from_head=True)

    def test_the_first_files_of_a_backend_are_accepted(self):
        self.assertEqual(self.staged(), "")
        other = self.HOME + "/zz_memory.sats"
        self.assertEqual(self.staged(blobs={self.TOML: self.listing(self.NEW, other), other: self.TEXT}), "")

    def test_they_hold_no_c(self):
        for line in ("static int zz;", "#define ZZ 1", "#include <a.h> int zz;", "extern int zz(void);"):
            self.assertIn("C in a file of declarations", self.staged(self.TEXT.replace('#include "zz.h"', line)), line)
        for value in ("zz()", "A | B", "(A)", ""):
            self.assertIn("$extval of an expression", self.staged(self.TEXT.replace("MAP_FAILED", value)), value)
        self.assertIn("more than a type", self.staged(self.TEXT.replace("int fd[28]", "int fd[sizeof(int)]")))

    def test_they_bind_functions_the_table_knows(self):
        self.assertIn("zz_socket has no row", self.staged(blobs={self.CALLS: self.calls}))
        self.assertIn("zz_close has no row", self.staged(self.TEXT.replace("fun close", "fun zz_close")))
        self.assertIn("syscall belongs to src/os_linux", self.staged(self.TEXT.replace("mac#zz_socket", "mac#syscall")))
        self.assertIn("XOpenDisplay belongs to", self.staged(self.TEXT.replace("mac#zz_socket", "mac#XOpenDisplay")))
        self.assertIn("__tls_get_addr has no row", self.staged(self.TEXT.replace("mac#zz_socket", "mac#__tls_get_addr")))
        for text in ("ext#zz_socket", "sta#zz_socket", "mac#zz_socket + 1"):
            self.assertIn("only a function of C", self.staged(self.TEXT.replace("mac#zz_socket", text)), text)

    def test_the_window_of_android_names_what_java_calls(self):
        def fault(name, path="src/win_android/window_c.sats"):
            text = f'fun java_run(env: ptr): int = "{name}"\n'
            return gate.declarations_fault(gate.lex(path, text), gate.tomllib.loads(self.calls)) or ""
        self.assertEqual(fault("ext#Java_org_anthracite_Native_run"), "")
        for name in ("ext#Java_org_anthracite_Native_", "ext#Java_org_anthracite_Native_run2", "ext#Java_org_other_Native_run",
                     "ext#anth_run", "ext#run", "sta#Java_org_anthracite_Native_run"):
            self.assertIn("only a function of C", fault(name), name)
        self.assertIn("has no row", fault("mac#Java_org_anthracite_Native_run"))
        for path in ("src/surf_gl_android/egl_c.sats", "src/win_x11/x11.sats", "src/win_android_more/a.sats"):
            self.assertIn("only a function of C", fault("ext#Java_org_anthracite_Native_run", path), path)

    def test_only_a_backend_directory_without_a_boundary_has_first_files(self):
        def alone(name):
            return self.staged(blobs={self.TOML: self.listing(name), name: self.TEXT, self.NEW: None})
        self.assertIn("nothing moved", alone("src/zz/socket.sats"))
        self.assertIn("nothing moved", alone("src/gfx/zz_socket.sats"))
        self.assertIn("src/win_x11 has its C boundary already", alone("src/win_x11/zz_socket.sats"))
        self.assertIn("is no .sats", alone(self.HOME + "/zz_socket.dats"))
        self.assertIn("is no .sats", self.staged(blobs={self.TOML: self.listing(self.NEW, "src/zz/socket.sats"),
                                                        "src/zz/socket.sats": self.TEXT}))
        self.assertIn("not a new file", self.staged(blobs={self.NEW: None}))

    def test_nothing_else_of_the_table_grows_with_them(self):
        root = self.listing(self.NEW).replace("root_inline_c = [\n", f'root_inline_c = [\n  "{self.NEW}",\n')
        self.assertIn("only the list of files", self.staged(blobs={self.TOML: root}))
        source = self.HOME + "/zz.c"
        listed = self.listing(self.NEW).replace('  "src/airlock.cats",\n', f'  "src/airlock.cats",\n  "{source}",\n', 1)
        self.assertIn("[c_sources] refused", self.staged(blobs={self.TOML: listed, source: "int zz;\n"}))


def gate_check(files: dict) -> list:
    return [(v.path, v.rule) for v in gate.check(files, CFG, {"ATS003"})]


if __name__ == "__main__":
    unittest.main()
