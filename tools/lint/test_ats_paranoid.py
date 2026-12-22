#!/usr/bin/env python3
"""tools/lint/ats_paranoid.py sözleşmeleri: her kural en az bir örnekte alarm üretir,
kapının (ats_purity) her kuralı PX00 olarak geçer, staged modu dosya bazındaki artışı ve
araç değişikliğini yakalar. Tablodaki hiçbir kural testsiz kalamaz."""

import contextlib
import io
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ats_paranoid as px  # noqa: E402

DATS = "src/x/sample.dats"
SATS = "src/x/sample.sats"
TEST = "tests/x/sample_cases.dats"

# kod -> (yol, metin)
SAMPLES = {
    "PX01": (DATS, "val x = $UN.cast{int}(p)\n"),
    "PX02": (DATS, "extern castfn c(x: int): uint\n"),
    "PX03": (DATS, "assume Foo = int\n"),
    "PX04": (DATS, "val i = g1ofg0(n)\n"),
    "PX05": (DATS, "val u = g0int2uint(n)\n"),
    "PX06": (DATS, "val y = case- x of | A() => 1\n"),
    "PX07": (DATS, "val y = case+ x of | A() => 1 | other => 2\n"),
    "PX08": (DATS, "%{\nint f(void) { return 1; }\n%}\n"),
    "PX09": (DATS, 'fun f(): int = "mac#f"\n'),
    "PX10": (DATS, "val () = while (true) ()\n"),
    "PX11": (DATS, "fun f(n: int): int = if n = 0 then 0 else f(n-1)\n"),
    "PX12": (DATS, "fun g{n:nat} .<n>. (n: int(n)): int = if n = 0 then 0 else 1 + g(n-1)\n"),
    "PX13": (DATS, "val n = airlock_nat(x)\n"),
    "PX14": (DATS, "val n = imax(0, x)\n"),
    "PX15": (DATS, "val i = airlock_below(x, 3)\n"),
    "PX16": (DATS, "val b = buf_get(buf, i)\n"),
    "PX17": (DATS, "val _ = seen_int(x)\n"),
    "PX18": (DATS, "val n = case+ r of | ~ParseRejected(e) => 0 | ~ParseAccepted(v) => v\n"),
    "PX19": (SATS, "fun f(x: int(3)): int\n"),
    "PX20": (DATS, "val n = ~1\n"),
    "PX21": (SATS, "fun f(x: int): bool\n"),
    "PX22": (DATS, "val n = iadd(a, b)\n"),
    "PX23": (DATS, "val n = imul(a, b)\n"),
    "PX24": (DATS, "val n = idiv(a, b)\n"),
    "PX25": (DATS, "datatype T = A of int\n"),
    "PX26": (DATS, "val b = mem_byte(p, 0)\n"),
    "PX27": (DATS, "val f = lam (x: int): int => x\n"),
    "PX28": (DATS, "var counter: int = 0\n"),
    "PX29": (DATS, "fun f{n:int}(x: int(n)): void = ()\n"),
    "PX30": (DATS, "extern fun f(): void\n"),
    "PX31": (TEST, "implement t_cases() = 0\n"),
    "PX32": ("src/x/sample.c", "int f(void) { return 1; }\n"),
    "PX33": ("src/x/sample.c", "int f(void) { for (;;) {} }\n"),
    "PX35": (DATS, "val () = $showtype(x)\n"),
    "PX36": (DATS, "val () = ptr_free(p)\n"),
    "PX37": (DATS, "val p = the_null_ptr\n"),
    "PX38": (DATS, "val n = if ok then 3 else 0\n"),
    "PX40": (DATS, "#define ATS_DYNLOADFLAG 0\n"),
    "PX41": ("cmake/Sample.cmake", "set_tests_properties(a PROPERTIES DISABLED TRUE)\n"),
    "PX43": (DATS, "(* TODO: prove this *)\nval x = 1\n"),
    "PX44": (DATS, 'staload "os/fs.sats"\n'),
    "PX45": ("src/data_font/glyph/x/sample.dats", "fun f(meta: GlyphRunMeta): int = 0\n"),
}
# Bu kurallar yalnızca özel yollarda üretilir; aşağıda ayrı testleri var.
SPECIAL = {"PX00", "PX34", "PX39", "PX42"}


def codes(path: str, text: str) -> list:
    return [a.code for a in px.collect({path: text}, {path})]


class EveryRuleFires(unittest.TestCase):
    def test_table_is_fully_covered(self):
        self.assertEqual(set(px.RULES), set(SAMPLES) | SPECIAL,
                         "her kuralın bir örneği (ya da özel testi) olmalı")

    def test_each_sample_fires_its_rule(self):
        for code, (path, text) in SAMPLES.items():
            with self.subTest(code=code):
                self.assertIn(code, codes(path, text))

    def test_comments_do_not_hide_but_do_not_fake(self):
        # yorumdaki kalıp kod alarmı üretmez (yalnızca PX43 ham metne bakar)
        self.assertNotIn("PX13", codes(DATS, "(* airlock_nat(x) *)\nval x = 1\n"))

    def test_large_record_by_value_only_in_hot_modules(self):
        # kural 9/10, F4: büyük kayıt değerle yalnız sıcak modülde alarm; & ve ! ile geçen alarm vermez
        hot = "src/data_font/glyph/x/sample.dats"
        self.assertIn("PX45", codes(hot, "fun f(core: GlyphCore): int = 0\n"))
        self.assertNotIn("PX45", codes(hot, "fun f(core: &GlyphCore): int = 0\n"))
        self.assertNotIn("PX45", codes(hot, "fun f(core: !GlyphView): int = 0\n"))
        self.assertNotIn("PX45", codes(DATS, "fun f(core: GlyphCore): int = 0\n"))

    def test_prfun_proved_in_the_matching_dats_is_not_an_axiom(self):
        sats = "src/x/lemma.sats"
        decl = "prfun lemma_fits{n:nat}(): [n >= 0] void\n"
        self.assertIn("PX02", codes(sats, decl))
        tree = {sats: decl, "src/x/lemma.dats": "primplement lemma_fits{n}() = ()\n"}
        self.assertNotIn("PX02", [a.code for a in px.collect(tree, {sats})])

    def test_vendor_is_not_scanned(self):
        self.assertFalse(px.wanted("vendor/stb/stb_image.h"))
        self.assertTrue(px.wanted("src/mem.cats"))
        self.assertFalse(any(p.startswith("vendor/") for p in px.read_tree(False)))

    def test_docstring_names_the_rule_range(self):
        last = max(c for c in px.RULES if c != "PX00")
        self.assertIn(f"PX01-{last}", px.__doc__)
        self.assertEqual(list(px.RULES), sorted(px.RULES), "kural tablosu sıralı olmalı")

    def test_raw_x11_event_reads_are_a_raw_face(self):
        # ingress Faz 4: plat_next/plat_reply/plat_read yalnız ingress'ten görülür
        self.assertIn("PX44", codes(DATS, 'staload "core_platform/x11_events.sats"\n'))
        self.assertNotIn("PX44", codes("src/ingress/ingress_event.dats", 'staload "core_platform/x11_events.sats"\n'))
        self.assertNotIn("PX44", codes(DATS, 'staload "core_platform/platform.sats"\n'))


class GateIsASubset(unittest.TestCase):
    """Kapının her kuralı izin listeleri boşaltılarak PX00 olarak geçer."""

    CASES = {
        "ATS001": (DATS, "val x = $UNSAFE.cast{int}(p)\n"),
        "ATS004": (DATS, "val i = g1ofg0(n)\n"),
        "ATS005": (DATS, "val y = case x of | A() => 1\n"),
        "ATS008": (DATS, 'fun f(): int = "mac#f"\n'),
        "ATS009": (DATS, "val () = while (true) ()\n"),
        "ATS010": (DATS, "fun f(n: int): int = if n = 0 then 0 else f(n-1)\n"),
        "ATS017": (DATS, "val n = airlock_nat(imax(0, x))\n"),
        "ATS018": (DATS, "val n = airlock_nat(x)\n"),
        "ATS019": (DATS, "val () = seen_int(x)\n"),
        "ATS021": (DATS, "val n = imax(0, x)\n"),
        "ATS022": (SATS, "fun f(x: int(3)): int\n"),
        "ATS024": (DATS, 'val () = println!("x")\n'),
        "ATS032": (DATS, "val n = iadd(a, b)\n"),
        "ATS036": (DATS, "val _ = parse(b)\n"),
    }

    def test_gate_rules_surface_as_px00(self):
        for rule, (path, text) in self.CASES.items():
            with self.subTest(rule=rule):
                # Modül bazındaki ratchet'ler (ATS024+) alarmı modül yoluna (src/x) yazar.
                found = [a.message for a in px.collect({path: text}, {path, "src/x"}) if a.code == "PX00"]
                self.assertTrue(any(m.startswith(rule) for m in found), found)

    def test_allowed_by_gate_is_still_reported_and_tagged(self):
        cfg = px.real_config()
        name, owner = next(iter(cfg.assume.items()))
        alarms = px.collect({owner: f"assume {name} = {name}_\n"}, {owner})
        px03 = [a for a in alarms if a.code == "PX03"]
        self.assertTrue(px03 and "izinli" in px03[0].tags)
        self.assertTrue(any(a.code == "PX00" and "izinli" in a.tags for a in alarms))

    def test_justified_clamp_is_still_reported(self):
        alarms = px.collect({DATS: "(* clamp: dar panel *)\nval n = imax(0, x)\n"}, {DATS})
        self.assertTrue(any(a.code == "PX14" and "gerekçeli" in a.tags for a in alarms))


class Toml(unittest.TestCase):
    def test_every_exception_entry_is_reported(self):
        out = []
        px.toml_rules('[assume]\nBuf = "src/mem.dats"\n\n[[nonterminating]]\nfile = "a"\n',
                      lambda *a: out.append(px.Alarm(*a)), None)
        self.assertGreaterEqual(len([a for a in out if a.code == "PX34"]), 2)


class Staged(unittest.TestCase):
    """Geçici bir index ile --staged: değişen satır, dosya bazında artış, araç değişikliği."""

    def run_staged(self, blobs: dict) -> str:
        with tempfile.TemporaryDirectory() as tmp:
            index = os.path.join(tmp, "index")
            real_index = subprocess.check_output(["git", "rev-parse", "--git-path", "index"],
                                                 cwd=px.ROOT, text=True).strip()
            with open(os.path.join(px.ROOT, real_index), "rb") as f, open(index, "wb") as g:
                g.write(f.read())
            env = dict(os.environ, GIT_INDEX_FILE=index)
            old = os.environ.get("GIT_INDEX_FILE")
            os.environ["GIT_INDEX_FILE"] = index
            try:
                for path, text in blobs.items():
                    sha = subprocess.run(["git", "hash-object", "-w", "--stdin"], cwd=px.ROOT, env=env,
                                         input=text.encode(), capture_output=True, check=True).stdout.decode().strip()
                    subprocess.run(["git", "update-index", "--add", "--cacheinfo", f"100644,{sha},{path}"],
                                   cwd=px.ROOT, env=env, check=True)
                buf = io.StringIO()
                with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(io.StringIO()):
                    px.main(["--staged", "--no-explain"])
                return buf.getvalue()
            finally:
                if old is None:
                    os.environ.pop("GIT_INDEX_FILE", None)
                else:
                    os.environ["GIT_INDEX_FILE"] = old

    def test_changed_lines_ratchet_growth_and_tool_change(self):
        path = "src/foundation/mem_bytes.sats"
        text = (px.ROOT / path).read_text() + "fun bad(x: int): int = airlock_nat(imax(0, x))\n"
        lint = "tools/lint/ats_purity.py"
        out = self.run_staged({path: text, lint: (px.ROOT / lint).read_text() + "# gevşet\n"})
        self.assertIn("PX13", out)
        self.assertIn("PX14", out)
        self.assertIn("PX39", out)   # ATS017/018/021/022 dosya bazında (satır 1) artar
        self.assertIn("PX42", out)   # kapının kendisi değişiyor


if __name__ == "__main__":
    unittest.main()
