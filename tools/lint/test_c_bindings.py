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

PATH = "src/gfx_gl/gl.sats"        # a file of the [boundary] list
DECL = 'abst@ype Loc = $extype "int"\n'


def bindings(ats: str) -> list:
    cb.ALIASES.clear()
    cb.EXTYPES.clear()
    cb.STRUCTS.clear()
    cb.RESOLVED.clear()
    cb.CLASHES.clear()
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


class Bounds(unittest.TestCase):
    """A count wider than C's fits when the function bounds it; without the bound, or with one too high, it does not."""
    WAIT = 'fun wait{n:nat%s}(n: ulint(n)):<!wrt> int = "mac#c_wait"\n'

    def test_a_bounded_count_fits(self):
        self.assertEqual(verdict(self.WAIT % " | n <= 4294967295", ["unsigned int"], "int"), ([], []))
        self.assertEqual(verdict(self.WAIT % " | n <= 2147483647", ["int"], "int"), ([], []))

    def test_an_unbounded_one_does_not(self):
        self.assertEqual(len(verdict(self.WAIT % "", ["unsigned int"], "int")[0]), 1)
        self.assertEqual(len(verdict(self.WAIT % " | n <= 4294967296", ["unsigned int"], "int")[0]), 1)
        self.assertEqual(len(verdict(self.WAIT % " | n <= 4294967295", ["int"], "int")[0]), 1)

    def test_the_name_of_a_function_type_is_seen_through(self):
        types = {"fn_t": "void (int)", "word_t": "int"}
        self.assertEqual(cb.without_function_typedef("fn_t *", types), "void (*)(int)")
        self.assertEqual(cb.without_function_typedef("word_t *", types), "word_t *")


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


class SortedResult(unittest.TestCase):
    def test_a_result_that_names_a_static_of_a_parameter(self):
        text = 'fun ask(p: string, s: &int? >> opt(int, r == 0)): #[r:int] int(r) = "mac#c_ask"\n'
        self.assertEqual(verdict(text, ["const char *", "int *"], "int"), ([], []))
        self.assertEqual(len(verdict(text, ["const char *", "int *"], "long")[0]), 1)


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
        return cb.compare_fields(funcs) + [e for b in found for e in cb.compare(b, funcs, macros)[0]]

    def test_accept_and_reject(self):
        self.assertEqual(self.errors('fun get(): Loc = "mac#c_get"\nfun put(l: Loc): void = "mac#c_put"\n'), [])
        errors = self.errors('fun put(l: Loc): void = "mac#c_put_u"\n')
        self.assertEqual(len(errors), 1, errors)
        self.assertIn("parameter 1", errors[0])

    def test_a_c_name_stands_for_the_type_behind_it(self):
        named = 'abst@ype Named = $extype "loc_t"\n'
        self.assertEqual(self.errors(named + 'fun put(l: Named): void = "mac#c_put"\n'), [])
        errors = self.errors(named + 'fun put(l: Named): void = "mac#c_put_u"\n')
        self.assertEqual(len(errors), 1, errors)
        self.assertIn("parameter 1", errors[0])

    RESULTS = ("%{#\ntypedef unsigned long id_t_; typedef long count_t; typedef struct thing *thing_t;\n"
               "typedef struct thing thing;\n"
               "static inline loc_t c_loc(void) { return 3; }\n"
               "static inline id_t_ c_id(void) { return 3; }\n"
               "static inline count_t c_count(void) { return 3; }\n"
               "static inline thing_t c_thing(void) { return 0; }\n"
               "static inline thing_t *c_things(void) { return 0; }\n"
               "static inline thing *c_plain(void) { return 0; }\n%}\n"
               'abst@ype Id = $extype "id_t_"\nabst@ype Thing = $extype "thing_t"\n')

    def test_a_result_with_a_c_name_is_the_type_behind_it(self):
        self.assertEqual(self.errors(self.RESULTS + 'fun loc(): Loc = "mac#c_loc"\nfun id(): Id = "mac#c_id"\n'
                                     'fun thing(): Thing = "mac#c_thing"\n'), [])
        for wrong in ('fun loc(): Loc = "mac#c_id"\n', 'fun id(): Id = "mac#c_loc"\n', 'fun id(): Id = "mac#c_get"\n'):
            errors = self.errors(self.RESULTS + wrong)
            self.assertEqual(len(errors), 1, (wrong, errors))
            self.assertIn("result", errors[0])

    def test_a_plain_result_meets_the_type_behind_a_c_name(self):
        self.assertEqual(self.errors(self.RESULTS + 'fun count(): lint = "mac#c_count"\n'), [])
        for wrong in ("int", "double", "ptr"):
            errors = self.errors(self.RESULTS + f'fun count(): {wrong} = "mac#c_count"\n')
            self.assertEqual(len(errors), 1, (wrong, errors))
            self.assertIn("result", errors[0])

    def test_a_pointer_to_a_c_name_is_a_pointer(self):
        for name in ("thing", "things", "plain"):
            self.assertEqual(self.errors(self.RESULTS + f'fun get_{name}(): ptr = "mac#c_{name}"\n'), [])
            errors = self.errors(self.RESULTS + f'fun get_{name}(): int = "mac#c_{name}"\n')
            self.assertEqual(len(errors), 1, (name, errors))
        errors = self.errors(self.RESULTS + 'fun things(): Thing = "mac#c_things"\n')
        self.assertEqual(len(errors), 1, errors)

    STRUCT = ("%{#\ntypedef unsigned long id_t_; typedef struct { short a; short b; } pair_t;\n"
              "struct sample { id_t_ id; int size; long at; pair_t pair; const char *name; };\n"
              "static inline int c_ask(struct sample *restrict s) { return s->size; }\n"
              "static inline void c_raw(void *s) { (void)s; }\n%}\n"
              'typedef Pair = $extype_struct "pair_t" of { a = int, b = int }\n'
              "typedef Long = [v:int | v >= 0] llint(v)\n")

    def sample(self, fields: str, binding: str = 'fun ask(s: &Sample? >> _): int = "mac#c_ask"') -> list:
        return self.errors(self.STRUCT + f'typedef Sample = $extype_struct "struct sample" of {{\n{fields}\n}}\n{binding}\n')

    def test_struct_fields_meet_the_types_of_c(self):
        self.assertEqual(self.sample("id = ulint, size = llint, at = Long, pair = Pair, name = ptr"), [])
        self.assertEqual(self.sample("size = int", 'fun raw(s: &Sample): void = "mac#c_raw"'), [])

    def test_a_field_of_another_type_is_an_error(self):
        for field in ("id = lint", "at = int", "size = double", "pair = Sample", "pair = lint", "name = lint", "at = ptr"):
            errors = self.sample(field)
            self.assertEqual(len(errors), 1, (field, errors))
            self.assertIn(field.split()[0], errors[0])

    def test_one_name_is_one_struct(self):
        again = 'typedef Sample = $extype_struct "struct sample" of { at = Long }\n'
        self.assertEqual(len(self.sample("size = int", again)), 1)
        self.assertEqual(self.sample("at = Long", again), [])

    def test_a_reference_to_another_struct_is_an_error(self):
        errors = self.sample("size = int", 'fun ask(s: &Pair): int = "mac#c_ask"')
        self.assertEqual(len(errors), 1, errors)
        self.assertIn("&Pair", errors[0])

    ENUM = ("%{#\nenum plain { P0, P1 = 7, P2 }; enum full { F0, FMAX = 0xffffffff }; enum below { B0 = -1, B1 };\n"
            "enum wide { W0 = -1, W1 = 0x80000000 }; enum far; typedef enum plain plain_t;\n"
            "struct chosen { enum plain p; plain_t t; enum full f; enum below b; enum wide w; enum plain *at; int n; };\n"
            "static inline int c_choose(struct chosen *s, enum far *f) { (void)f; return s->n; }\n%}\n")

    def chosen(self, field: str) -> list:
        return self.errors(self.ENUM + f'typedef Chosen = $extype_struct "struct chosen" of {{\n{field}\n}}\n')

    def test_an_enum_has_the_sign_of_its_constants(self):
        for field in ("p = uint", "t = uint", "f = uint", "b = int"):
            self.assertEqual(self.chosen(field), [], field)
        for field in ("p = int", "t = int", "f = int", "b = uint", "p = usint", "p = ptr"):
            self.assertEqual(len(self.chosen(field)), 1, field)

    def test_a_wider_field_takes_an_enum_as_it_takes_an_int(self):
        self.assertEqual(self.chosen("p = ullint"), [])
        self.assertEqual(self.chosen("b = llint"), [])
        self.assertEqual(len(self.chosen("p = llint")), 1)

    def test_an_enum_past_32_bits_is_no_known_type(self):
        for ats in ("int", "uint", "llint", "ullint", "ptr"):
            self.assertEqual(len(self.chosen(f"w = {ats}")), 1, ats)

    def test_an_enum_without_a_definition_is_no_known_type(self):
        self.chosen("n = int")
        self.assertEqual(cb.c_class("enum far"), ("unknown", 0, True))
        self.assertEqual(cb.c_class("enum nowhere"), ("unknown", 0, True))
        self.assertEqual(cb.c_class("const enum plain"), ("int", 32, False))

    def test_a_pointer_to_an_enum_is_a_pointer(self):
        self.assertEqual(self.chosen("at = ptr"), [])
        self.assertEqual(len(self.chosen("at = uint")), 1)
        self.assertEqual(cb.c_class("enum plain *"), ("pointer", 64, True))


class Target(unittest.TestCase):
    TEXT = 'a\n#if defined(ANTHRACITE_ANDROID)\n#then\nfun x(): int = "mac#x"\n#else\nfun y(): int = "mac#y"\n#endif\nz\n'

    def test_only_the_declarations_of_the_build_are_read(self):
        for android, there, gone in ((True, "mac#x", "mac#y"), (False, "mac#y", "mac#x")):
            text = cb.of_target(self.TEXT, android)
            self.assertIn(there, text)
            self.assertNotIn(gone, text)
            self.assertEqual(text.count("\n"), self.TEXT.count("\n"))
            self.assertEqual([i for i, line in enumerate(text.split("\n")) if there in line],
                             [i for i, line in enumerate(self.TEXT.split("\n")) if there in line])

    def test_a_branch_without_another(self):
        alone = self.TEXT.replace('#else\nfun y(): int = "mac#y"\n', "")
        self.assertIn("mac#x", cb.of_target(alone, True))
        self.assertNotIn("mac#x", cb.of_target(alone, False))

    def test_other_conditions_stay(self):
        other = self.TEXT.replace("ANTHRACITE_ANDROID", "ANTHRACITE_OS_WIN")
        self.assertEqual(cb.of_target(other, True), other)


if __name__ == "__main__":
    unittest.main()
