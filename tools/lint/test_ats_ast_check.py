#!/usr/bin/env python3
"""Contracts for tools/lint/ats_ast_check.py: parsing of patsopt --jsonize-2
output (synthetic documents) and, when patsopt is available, end-to-end
fixtures the regex gate cannot see (an #include of a non-ATS suffix)."""

import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ats_ast_check as ast  # noqa: E402
import ats_purity as gate  # noqa: E402

CFG = gate.Config.load(gate.CONFIG)
ROOT = "/repo"


def loc(path, line, col=1):
    return f"{path}: 1(line={line}, offs={col}) -- 9(line={line}, offs={col + 8})"


def decl(path, line, node, col=1):
    return {"d2ecl_loc": loc(path, line, col), "d2ecl_node": node}


def expr(path, line, node, col=1):
    return {"d2exp_loc": loc(path, line, col), "d2exp_node": node}


def facts_of(doc, warnings=(), text=None):
    lines = (text or "").split("\n")
    ws = [ast.WARN.search(w) for w in warnings]
    return ast.Extractor(doc, ws, lambda p: lines, "/phome", ROOT).run()


def cst(stamp, sym, extdef=None):
    return {"d2cst_stamp": stamp, "d2cst_sym": sym, "d2cst_extdef": extdef or {"DCSTEXTDEFnone": [1]}}


class Parsing(unittest.TestCase):
    def test_loc(self):
        self.assertEqual(ast.parse_loc(loc("/repo/src/a.dats", 3, 5)), ("/repo/src/a.dats", 3, 5, 3, 13))
        self.assertIsNone(ast.parse_loc("garbage"))

    def test_declaration_kinds(self):
        f = "/repo/src/a.sats"
        doc = {"d2cstmap": [cst(1, "c1"), cst(2, "ax"), cst(3, "pf"), cst(4, "cb", {"DCSTEXTDEFsome_mac": ["cb_c"]})],
               "d2eclist": [
                   decl(f, 1, {"D2Cdcstdecs": [1, "DCKcastfn", [{"d2cst_stamp": 1}]]}),
                   decl(f, 2, {"D2Cdcstdecs": [1, "DCKpraxi", [{"d2cst_stamp": 2}]]}),
                   decl(f, 3, {"D2Cdcstdecs": [1, "DCKprfun", [{"d2cst_stamp": 3}]]}),
                   decl(f, 4, {"D2Cdcstdecs": [1, "DCKfun", [{"d2cst_stamp": 4}]]}),
                   decl(f, 5, {"D2Cstaload": [["$UN"], "/phome/prelude/SATS/unsafe.sats"]}),
                   decl(f, 6, {"D2Cexndecs": [[]]}),
                   decl(f, 7, {"D2Cextcode": [1, 1, "int x;"]}),
               ]}
        got = {(x["k"], x["l"], x["d"]) for x in facts_of(doc).facts}
        self.assertEqual(got, {("castfn", 1, "c1"), ("praxi", 2, "ax"), ("prfun_decl", 3, "pf"),
                               ("cbind", 4, "cb|mac|cb_c"), ("unsafe", 5, "staload unsafe.sats"),
                               ("exception", 6, ""), ("extcode", 7, "")})

    def test_included_file_keeps_its_own_name(self):
        doc = {"d2cstmap": [cst(1, "c1")], "d2eclist": [
            decl("/repo/src/a.dats", 1, {"D2Cinclude": [1, [
                decl("/repo/src/inner.hats", 40, {"D2Cdcstdecs": [1, "DCKcastfn", [{"d2cst_stamp": 1}]]})]]})]}
        ex = facts_of(doc)
        self.assertEqual([(x["f"], x["l"]) for x in ex.facts], [("src/inner.hats", 40)])
        self.assertIn("src/inner.hats", ex.reached)

    def test_ignored_nodes_use_warnings_and_text(self):
        f = "/repo/src/a.dats"
        doc = {"d2eclist": [{"d2ecl_loc": loc(f, 1), "d2ecl_node": {"D2Cvaldecs": ["VK_val_neg", []]}},
                            expr(f, 2, {"D2Eignored": []}), expr(f, 3, {"D2Eignored": []}),
                            expr(f, 4, {"D2Eignored": []}), expr(f, 5, {"D2Ecasehead": ["CK_case_neg", {}, []]})]}
        text = "x\nwhile (a) (b)\nMYMAC(1)\n$raise(E)\nx"
        warns = ["warning(ATS): [jsonize_d2exp]: ignored: D2Ewhile(a)", "warning(ATS): [jsonize_d2exp]: ignored: D2Emac(MYMAC)",
                 "warning(ATS): [jsonize_d2exp]: ignored: D2Eraise(E)"]
        ex = facts_of(doc, warns, text)
        self.assertEqual({(x["k"], x["l"]) for x in ex.facts}, {("val_neg", 1), ("loop", 2), ("raise", 4), ("case_neg", 5)})
        self.assertEqual(list(ex.macros), [("src/a.dats", "MYMAC")])

    def test_text_beats_a_misaligned_warning(self):
        f = "/repo/src/a.dats"
        doc = {"d2eclist": [expr(f, 1, {"D2Eignored": []})]}
        ex = facts_of(doc, ["warning(ATS): [jsonize_d2exp]: ignored: D2Emac(x)"], "$effmask_all(1)")
        self.assertEqual([x["k"] for x in ex.facts], ["effmask"])

    def test_unsafe_alias_and_lift_and_raw_ptr(self):
        f = "/repo/src/a.dats"
        doc = {"d2cstmap": [cst(1, "cast"), cst(2, "ptr0_get")],
               "d2eclist": [decl(f, 1, {"D2Cstaload": [["U"], "/phome/prelude/SATS/unsafe.sats"]}),
                            expr(f, 2, {"D2Ecst": [{"d2cst_stamp": 1}]}),
                            expr(f, 3, {"D2Esym": [{"d2sym_sym": "g1ofg0"}]}),
                            expr(f, 4, {"D2Ecst": [{"d2cst_stamp": 2}]})]}
        ex = facts_of(doc, text="x\nU.cast{int}(1)\ng1ofg0(1)\nptr0_get(p)")
        self.assertEqual({(x["k"], x["l"]) for x in ex.facts},
                         {("unsafe", 1), ("unsafe", 2), ("lift", 3), ("raw_ptr", 4)})

    def test_assume_from_ignored_decl(self):
        f = "/repo/src/a.dats"
        doc = {"d2eclist": [{"d2ecl_loc": loc(f, 2), "d2ecl_node": {"D2Cignored": []}}]}
        ex = facts_of(doc, text="x\nassume Buf = ptr")
        self.assertEqual([(x["k"], x["d"]) for x in ex.facts], [("assume", "Buf")])


def fact(kind, path, detail="", line=1):
    return {"k": kind, "f": path, "l": line, "c": 1, "d": detail}


def run(facts, reached=(), hits=(), scanned=("src/x.dats",), units=("src/x.dats",)):
    return ast.evaluate(facts, set(reached), CFG, set(hits), set(scanned), set(units))


def errors(issues):
    return [(i.rule, i.path) for i in issues if i.level == "error"]


APPROVED = [fact("assume", p, n) for n, p in CFG.assume.items()]


class Policy(unittest.TestCase):
    def check(self, facts, **kw):
        return [e for e in errors(run(facts + APPROVED, **kw)) if e[1] == "src/x.dats" or e[0] == "COVER"]

    def test_clean(self):
        self.assertEqual(self.check([]), [])

    def test_forbidden_constructs(self):
        for kind, rule in (("unsafe", "ATS001"), ("castfn", "ATS002"), ("praxi", "ATS002"), ("case_neg", "ATS005"),
                           ("val_neg", "ATS005"), ("loop", "ATS009"), ("raise", "ATS009"), ("try", "ATS009"),
                           ("exception", "ATS009"), ("effmask", "ATS009"), ("extfcall", "ATS009"),
                           ("raw_ptr", "ATS009")):
            self.assertEqual(self.check([fact(kind, "src/x.dats")]), [(rule, "src/x.dats")], kind)

    def test_gate_agreement_tag(self):
        i = run([fact("castfn", "src/x.dats")])
        self.assertIn("gate=MISSED", [x for x in i if x.rule == "ATS002"][0].text)
        i = run([fact("castfn", "src/x.dats")], hits={("src/x.dats", "ATS002")})
        self.assertIn("gate=flagged", [x for x in i if x.rule == "ATS002"][0].text)

    def test_proof_function_needs_implementation(self):
        self.assertEqual(self.check([fact("prfun_decl", "src/x.dats", "lem")]), [("ATS002", "src/x.dats")])
        self.assertEqual(self.check([fact("prfun_decl", "src/x.dats", "lem"), fact("impl", "src/y.dats", "lem")]), [])

    def test_assume_policy(self):
        self.assertIn(("ATS003", "src/x.dats"), self.check([fact("assume", "src/x.dats", "Buf")]))
        self.assertTrue(errors(run([fact("assume", "src/other.dats", "Buf")] + APPROVED)))
        owner_missing = errors(run([], units={"src/mem.dats"}))
        self.assertIn(("ATS003", "src/mem.dats"), owner_missing)

    def test_boundary_only_constructs(self):
        for kind in ("extcode", "extval", "extval_decl"):
            self.assertTrue(self.check([fact(kind, "src/x.dats")]), kind)
        self.assertEqual(self.check([fact("cbind", "src/x.dats", "f|mac|f_c")]), [("ATS008", "src/x.dats")])
        self.assertEqual(self.check([fact("cbind", "src/x.dats", "f|mac|f_c"), fact("impl", "src/x.dats", "f")]), [])
        self.assertEqual(self.check([fact("cbind", "src/airlock.sats", "f|mac|f_c")]), [])
        self.assertEqual(self.check([fact("cbind", "src/x.dats", "d|mac|anth_die_int")]), [("ATS008", "src/x.dats")])
        self.assertEqual(self.check([fact("lift", "src/x.dats", "g1ofg0")]), [("ATS004", "src/x.dats")])
        self.assertIn(("ATS004", "src/airlock.sats"),
                      errors(run([fact("lift", "src/airlock.sats", "g1ofg0")] + APPROVED)))

    def test_unscanned_file_is_an_error(self):
        self.assertEqual(self.check([], reached={"src/hidden.inc"}), [("COVER", "src/hidden.inc")])

    def test_notes(self):
        notes = [i for i in run([], hits={("src/x.dats", "ATS001")}) if i.level == "note"]
        self.assertEqual([(n.rule, n.path) for n in notes], [("ATS001", "src/x.dats")])
        dead = [i for i in run([], scanned={"src/x.dats", "src/d.hats"}) if i.level == "note"]
        self.assertEqual([(n.rule, n.path) for n in dead], [("COVER", "src/d.hats")])


def patsopt():
    try:
        return ast.find_patsopt()
    except SystemExit:
        return None


@unittest.skipUnless(patsopt(), "patsopt not available")
class Names(unittest.TestCase):
    def test_a_backend_directory_is_read_as_its_build_compiles_it(self):
        for rel, names in (("src/gfx_cpu/fill.dats", ["ANTHRACITE_GFX_CPU"]),
                           ("src/surf_cpu_wl/private/a.dats", ["ANTHRACITE_GFX_CPU", "ANTHRACITE_WIN_WL"]),
                           ("tests/win_wl/a_contracts.dats", ["ANTHRACITE_WIN_WL"]),
                           ("src/os_win/base/a.dats", ["ANTHRACITE_WIN_WIN32", "ANTHRACITE_OS_WIN"]),
                           ("src/surf_dx_win32/a.dats", ["ANTHRACITE_GFX_DX", "ANTHRACITE_WIN_WIN32", "ANTHRACITE_OS_WIN"]),
                           ("src/win/a.dats", []),
                           ("src/gfx/gfx.sats", []), ("src/win_x11/x11.sats", []), ("src/mem.sats", [])):
            self.assertEqual(ast.unit_names(rel), names, rel)


class EndToEnd(unittest.TestCase):
    """Real patsopt on fixtures in a scratch tree."""

    def analyse(self, files: dict):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp).resolve()
            for name, text in files.items():
                (root / name).write_text(text)
            home = os.environ.get("PATSHOME", "")
            out = {}
            for name in files:
                if not name.endswith(".dats"):
                    continue
                proc = subprocess.run([patsopt(), "--jsonize-2", "-IATS", ".", "-d", name], cwd=root,
                                      capture_output=True, text=True, env=dict(os.environ, PATSHOME=home))
                self.assertEqual(proc.returncode, 0, proc.stderr)
                out[name] = ast.result_from(proc.stdout, proc.stderr, name, home, root)
            return out

    def evaluate(self, res, scanned):
        facts = [f for r in res.values() for f in r["facts"]]
        reached = {p for r in res.values() for p in r["reached"]}
        return run(facts, reached=reached, scanned=scanned, units=set(res))

    def test_castfn_hidden_in_include_of_unscanned_suffix(self):
        files = {"a.dats": '#include "payload.inc"\nval x = 1\n',
                 "payload.inc": "extern castfn sneak(x: int): int\n"}
        issues = self.evaluate(self.analyse(files), scanned={"a.dats"})
        got = {(i.rule, i.path) for i in issues if i.level == "error"}
        self.assertIn(("ATS002", "payload.inc"), got)
        self.assertIn(("COVER", "payload.inc"), got)
        # The regex gate, given only the tracked file, sees nothing.
        self.assertEqual(gate.check({"a.dats": files["a.dats"]}, CFG, {"ATS002"}), [])

    def test_violation_in_included_hats_is_located_there(self):
        files = {"a.dats": '#include "inner.hats"\n',
                 "inner.hats": "fun f(x: int): int = let val- 1 = x in 2 end\n"}
        issues = self.evaluate(self.analyse(files), scanned={"a.dats", "inner.hats"})
        got = [(i.rule, i.path, i.line) for i in issues if i.level == "error"]
        self.assertEqual(got, [("ATS005", "inner.hats", 1)])

    def test_loops_are_seen(self):
        files = {"a.dats": "fun f(): void = let var i: int = 0 in while (i < 3) (i := i + 1) end\n"
                           "fun g(): void = for (;;) ()\n"}
        issues = self.evaluate(self.analyse(files), scanned={"a.dats"})
        self.assertEqual([(i.rule, i.line) for i in issues if i.level == "error"], [("ATS009", 1), ("ATS009", 2)])

    def test_clean_file(self):
        files = {"a.dats": "fun f(x: int): int = if x > 0 then x else 0\n"}
        self.assertEqual(self.evaluate(self.analyse(files), scanned={"a.dats"}), [])


if __name__ == "__main__":
    unittest.main()
