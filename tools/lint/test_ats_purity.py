#!/usr/bin/env python3
"""Rule-by-rule contracts for tools/lint/ats_purity.py (positive and negative)."""

import pathlib
import sys
import unittest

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
        main = "src/main.dats"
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
        self.assertIn("ATS008", one('fun f(): int = "mac#anth_die_int"\n', path="src/os/fs.sats"))
        exported = {"src/x/e.sats": 'fun f(): int = "mac#anth_f"\n',
                    "src/x/e.dats": "implement f() = 1\n"}
        self.assertNotIn("ATS008", [r for _, r in rules(exported, "ATS008")])
        self.assertEqual(one('fun f(): int = "mac#f"\n', "ATS008", path="src/os/fs.sats"), [])
        roots = "%{^\n#define ANTH_KERNEL_ARENA_IMPL 1\n#include \"core_runtime/kernel/kernel.cats\"\nANTH_KERNEL_ARENA_ROOTS()\n%}\n"
        self.assertEqual(one(roots, "ATS007", path="src/core_runtime/kernel/arena.dats"), [])
        self.assertIn("ATS007", one("%{^\nstatic int x;\n%}\n", path="src/core_runtime/kernel/arena.dats"))

    def test_escapes(self):
        for text in ("val x = $extfcall(int, \"f\")\n", "val () = while (true) ()\n",
                     "exception Oops of ()\n", "val x = $effmask_all(f())\n",
                     "val v = ptr0_get<int>(p)\n", "extern val errno: int\n",
                     "val k = $extval(int, \"K\")\n"):
            self.assertIn("ATS009", one(text), text)
        self.assertEqual(one('macdef K = $extval(int, "K")\n', "ATS009", path="src/core_render/gl.sats"), [])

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

    def test_dynamic_offsets(self):
        self.assertIn("ATS015", one("val v = buf_get(b, i)\n", "ATS015"))
        self.assertEqual(one("val v = bufn_get(b, i)\n", "ATS015"), [])

    def test_c_sources(self):
        self.assertIn("ATS011", [r for _, r in rules({"src/x/new.cats": "int f(void){return 1;}\n"}, "ATS011")])
        loop = {"src/airlock.cats": "void f(void){ for(;;){} }\n"}
        self.assertIn("ATS011", [r for _, r in rules(loop, "ATS011")])
        grown = {"src/os/fs.cats": "while(1){}\n" * (CFG.legacy_c_loops["src/os/fs.cats"] + 1)}
        self.assertIn("ATS011", [r for _, r in rules(grown, "ATS011")])


def gate_check(files: dict) -> list:
    return [(v.path, v.rule) for v in gate.check(files, CFG, {"ATS003"})]


if __name__ == "__main__":
    unittest.main()
