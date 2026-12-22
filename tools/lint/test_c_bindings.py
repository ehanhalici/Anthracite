#!/usr/bin/env python3
"""Rule tests for c_bindings.py: a type declared `abst@ype T = $extype "c type"` is compared with
the C declaration, by hand-written C views and through clang on a small boundary file."""

import os
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import c_bindings as cb  # noqa: E402

PATH = "src/core_render/gl.sats"        # a file of the [boundary] list
DECL = 'abst@ype Loc = $extype "int"\n'


def bindings(ats: str) -> list:
    cb.ALIASES.clear()
    cb.EXTYPES.clear()
    return cb.ats_bindings({PATH: ats}, cb.gate.Config.load(cb.gate.CONFIG))


def verdict(ats: str, params: list, result: str) -> tuple:
    (binding,) = bindings(ats)
    return cb.compare(binding, {binding["c"]: (params, result, False)}, set())


class Proofs(unittest.TestCase):
    """Proof arguments and proof results are erased: the C side has only the rest."""
    PUT = 'fun put{w:nat}(pf: !Held(w, 0) | w: int w, v: uint):<!wrt> void = "mac#c_put"\n'
    LOCK = 'fun lock{w:nat}(w: int w):<!ref> (Held(w, 0) | void) = "mac#c_lock"\n'

    def test_the_dynamic_part_is_compared(self):
        self.assertEqual(verdict(self.PUT, ["int", "unsigned int"], "void"), ([], []))
        self.assertEqual(verdict(self.LOCK, ["int"], "void"), ([], []))

    def test_a_signature_of_proofs_only_has_no_parameter(self):
        text = 'fun unlock(pf: Held(w, 0) | (*none*) ):<!wrt> void = "mac#c_unlock"\n'
        self.assertEqual(verdict(text, [], "void"), ([], []))
        self.assertEqual(len(verdict(text, ["int"], "void")[0]), 1)

    def test_a_wrong_dynamic_part_is_an_error(self):
        self.assertEqual(len(verdict(self.PUT, ["int", "long"], "void")[0]), 1)
        self.assertEqual(len(verdict(self.PUT, ["int"], "void")[0]), 1)
        self.assertEqual(len(verdict(self.LOCK, ["int"], "int")[0]), 1)

    def test_a_bar_inside_brackets_is_no_proof_bar(self):
        text = 'fun get(i: [i:nat | i < 8] int i): [v:int | v >= 0] int v = "mac#c_get"\n'
        self.assertEqual(verdict(text, ["int"], "int"), ([], []))
        self.assertEqual(len(verdict(text, ["long"], "int")[0]), 1)


class Extype(unittest.TestCase):
    def accepted(self, *case):
        self.assertEqual(verdict(*case), ([], []))

    def rejected(self, needle, *case):
        errors, _ = verdict(*case)
        self.assertEqual(len(errors), 1, errors)
        self.assertIn(needle, errors[0])

    def test_same_type_is_accepted(self):
        self.accepted(DECL + 'fun get(p: uint): Loc = "mac#c_get"\n', ["unsigned int"], "int")
        self.accepted(DECL + 'fun put(l: Loc, v: int): void = "mac#c_put"\n', ["int", "int"], "void")
        self.accepted(DECL + 'fun put(l: Loc): void = "mac#c_put"\n', ["const int"], "void")

    def test_alias_of_an_extype_is_read(self):
        text = DECL + 'typedef Place = Loc\nfun put(l: Place): void = "mac#c_put"\n'
        self.accepted(text, ["int"], "void")
        self.rejected("parameter 1", text, ["long"], "void")

    def test_other_types_are_rejected(self):
        put = DECL + 'fun put(l: Loc): void = "mac#c_put"\n'
        for c in ("unsigned int", "long", "short", "float", "int *", "void"):
            with self.subTest(c=c):
                self.rejected("parameter 1", put, [c], "void")
        self.rejected("result", DECL + 'fun get(): Loc = "mac#c_get"\n', [], "unsigned int")

    def test_an_unknown_c_type_is_an_error_not_a_note(self):
        self.rejected("unclassified", DECL + 'fun put(l: Loc): void = "mac#c_put"\n', ["GLmystery"], "void")

    def test_the_declared_spelling_counts(self):
        text = 'abst@ype Loc = $extype "unsigned int"\nfun put(l: Loc): void = "mac#c_put"\n'
        self.rejected("$extype", text, ["int"], "void")
        self.accepted(text, ["unsigned int"], "void")

    def test_two_declarations_must_agree(self):
        text = DECL + 'abst@ype Loc = $extype "long"\nfun put(l: Loc): void = "mac#c_put"\n'
        self.rejected("different C types", text, ["int"], "void")

    def test_a_declaration_in_a_comment_does_not_count(self):
        text = '(* abst@ype Loc = $extype "int" *)\nfun put(l: Loc): void = "mac#c_put"\n'
        self.rejected("parameter 1", text, ["int"], "void")

    def test_a_reference_stays_a_pointer(self):
        text = DECL + 'fun fill(l: &Loc? >> Loc): void = "mac#c_fill"\n'
        self.accepted(text, ["int *"], "void")
        self.rejected("parameter 1", text, ["int"], "void")


@unittest.skipUnless(os.environ.get("PATSHOME"), "PATSHOME is not set")
class ThroughClang(unittest.TestCase):
    """The same through the probe unit: the types come from clang, typedefs resolved."""

    C = ("%{#\ntypedef int loc_t;\n"
         "static inline int c_get(void) { return 3; }\n"
         "static inline void c_put(loc_t l) { (void)l; }\n"
         "static inline void c_put_u(unsigned l) { (void)l; }\n%}\n")

    def errors(self, ats: str) -> list:
        files = {PATH: self.C + DECL + ats}
        found = bindings(files[PATH])
        with tempfile.TemporaryDirectory() as build:
            probe = cb.probe_source(files, cb.gate.Config.load(cb.gate.CONFIG))
            funcs, macros = cb.clang_view(probe, pathlib.Path(build))
        return [e for b in found for e in cb.compare(b, funcs, macros)[0]]

    def test_accept_and_reject(self):
        self.assertEqual(self.errors('fun get(): Loc = "mac#c_get"\nfun put(l: Loc): void = "mac#c_put"\n'), [])
        errors = self.errors('fun put(l: Loc): void = "mac#c_put_u"\n')
        self.assertEqual(len(errors), 1, errors)
        self.assertIn("parameter 1", errors[0])


if __name__ == "__main__":
    unittest.main()
