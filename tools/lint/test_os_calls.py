#!/usr/bin/env python3
"""Rule-by-rule contracts for tools/lint/os_calls.py (positive and negative), and its reading of real objects."""

import pathlib
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import os_calls as gate  # noqa: E402

TABLE = {
    "iso_c": {"fopen": "7.19.5.3"},
    "posix": {"openat": "XSH"},
    "system": {"renameat2": {"where": ["src/os_linux"], "elsewhere": "x"}},
    "library": {"gl": {"names": r"gl[A-Z]\w*", "where": ["src/gfx_gl"]}},
    "toolchain": {"__libc_start_main": "start"},
    "features": {"_GNU_SOURCE": ["src/a.c"]},
}
USED = {
    "fopen": {"src/data/d.dats"}, "openat": {"src/os_posix/f.dats"}, "renameat2": {"src/os_linux/f.dats"},
    "glClear": {"src/gfx_gl/g.dats"}, "__libc_start_main": {"anthracite"},
}


def rules(changed=None, table=TABLE):
    return sorted(e.split()[0] for e in gate.check_calls({**USED, **(changed or {})}, table))


class Calls(unittest.TestCase):
    def test_a_table_equal_to_the_program_passes(self):
        self.assertEqual(rules(), [])

    def test_unlisted_name(self):
        self.assertEqual(rules({"strcasestr": {"src/data/d.dats"}}), ["S001"])

    def test_stale_row(self):
        self.assertEqual(rules(table={**TABLE, "posix": {"openat": "XSH", "poll": "XSH"}}), ["S002"])
        self.assertEqual(rules(table={**TABLE, "iso_c": {"fopen": "x", "puts": {"only": "debug builds"}}}), [])

    def test_one_static_file_judges_no_row(self):
        table = {**TABLE, "posix": {"openat": "XSH", "poll": "XSH"}}
        self.assertEqual(gate.check_calls(USED, table, whole=False), [])
        self.assertEqual([e.split()[0] for e in gate.check_calls({**USED, "strcasestr": {"src/d.dats"}}, table, whole=False)], ["S001"])

    def test_a_row_of_a_backend_that_is_not_built(self):
        def stale(table, built):
            return sorted(e.split()[2] for e in gate.check_calls(USED, table, built) if e.startswith("S002"))
        gl, wayland = {"src/gfx_gl", "src/win_x11"}, {"src/gfx_gl", "src/win_wl"}
        more = {**TABLE, "posix": {"openat": "XSH", "sendmsg": {"standard": "XSH", "only": ["src/win_wl"]}},
                "library": {**TABLE["library"], "x11": {"names": r"X[A-Z]\w*", "where": ["src/win_x11", "src/surf_gl_x11"]}}}
        self.assertEqual(stale(more, gl), ["x11"])
        self.assertEqual(stale(more, wayland), ["sendmsg"])
        self.assertEqual(stale(more, None), ["sendmsg", "x11"])     # a build that does not say judges all

    def test_posix_outside_the_backends(self):
        self.assertEqual(rules({"openat": {"src/data/d.dats"}}), ["S003"])
        self.assertEqual(rules({"openat": {"src/os/files.dats"}}), ["S003"])
        self.assertEqual(rules({"openat": {"src/core_runtime/kernel/arena.dats"}}), [])
        self.assertEqual(rules({"openat": {"src/os_posix/base/p.dats"}}), [])

    def test_a_program_for_windows(self):
        built = {"src/os_win", "src/win_win32"}
        table = {**TABLE, "win32": {"CreateFileW": {"dll": "kernel32", "where": ["src/os_win"]},
                                    "BitBlt": {"dll": "gdi32", "where": ["src/surf_cpu_win32"]}}}
        used = {"fopen": {"src/data/d.dats"}, "CreateFileW": {"src/os_win/f.dats"}}

        def told(changed, table=table):
            return sorted(e.split()[0] for e in gate.check_calls({**used, **changed}, table, built, whole=False))
        self.assertEqual(told({}), [])
        self.assertEqual(told({"openat": {"src/os_win/f.dats"}}), ["S006"])
        self.assertEqual(told({"CreateFileW": {"src/win_win32/f.dats"}}), ["S004"])
        self.assertEqual(told({}, {**table, "win32": {**table["win32"], "ReadFile": {"dll": "kernel32", "where": ["src/os_win"]}}}), ["S002"])
        self.assertEqual(sorted(e.split()[2] for e in gate.check_calls(USED, table, {"src/os_linux", "src/gfx_gl"})), [])

    def test_system_and_library_names_stay_in_their_directories(self):
        self.assertEqual(rules({"renameat2": {"src/os_posix/f.dats"}}), ["S004"])
        self.assertEqual(rules({"glClear": {"src/gfx/g.dats"}}), ["S004"])


class Features(unittest.TestCase):
    def check(self, texts):
        return sorted(e.split()[0] for e in gate.check_features(texts, TABLE))

    def test_macros(self):
        self.assertEqual(self.check({"src/a.c": "#define _GNU_SOURCE 1\n"}), [])
        self.assertEqual(self.check({"src/a.c": "#define _GNU_SOURCE 1\n", "src/b.cats": "#define _GNU_SOURCE\n"}), ["S005"])
        self.assertEqual(self.check({"src/a.c": "#define _GNU_SOURCE\n", "src/b.cats": "/* not _GNU_SOURCE */\n"}), [])
        self.assertEqual(self.check({"src/a.c": "\n"}), ["S002"])

    def test_a_macro_given_on_the_command_line(self):
        self.assertEqual(self.check({"src/a.c": "#define _GNU_SOURCE\n",
                                     "CMakeLists.txt": 'set(CMAKE_C_FLAGS "-D_DEFAULT_SOURCE")\n'}), ["S005"])


class Objects(unittest.TestCase):
    """A small unit, compiled as the two kinds of object a build writes."""

    CODE = ("extern int openat(int, const char *, int, ...); extern char *strcasestr(const char *, const char *);\n"
            "static inline int unused(void) { return openat(1, 0, 0); }\n"
            "int shared_state = 1;\nint call(const char *a) { return strcasestr(a, a) != 0; }\n")

    def test_names_are_read_from_elf_and_bitcode(self):
        with tempfile.TemporaryDirectory() as directory:
            unit = pathlib.Path(directory, "u.c")
            unit.write_text(self.CODE)
            for flags in (["-O2"], ["-O2", "-flto=thin"]):
                target = unit.with_suffix(".o")
                subprocess.run(["clang", "-w", "-c", *flags, str(unit), "-o", str(target)], check=True, capture_output=True)
                needed, defined = gate.symbols(target)
                self.assertEqual((needed, defined), ({"strcasestr"}, {"call", "shared_state"}), flags)

    def test_a_scanf_of_one_edition_is_scanf_and_assembled_names_are_defined(self):
        code = ('extern int __isoc23_sscanf(const char *, const char *, ...); extern char begin[];\n'
                '__asm__(".globl begin\\nbegin: .byte 0\\n");\n'
                'int call(void) { return __isoc23_sscanf(begin, ""); }\n')
        with tempfile.TemporaryDirectory() as directory:
            unit = pathlib.Path(directory, "u.c")
            unit.write_text(code)
            for flags in (["-O2"], ["-O2", "-flto=thin"]):
                target = unit.with_suffix(".o")
                subprocess.run(["clang", "-w", "-c", *flags, str(unit), "-o", str(target)], check=True, capture_output=True)
                needed, defined = gate.symbols(target)
                self.assertEqual((needed - defined, defined), ({"sscanf"}, {"call", "begin"}), flags)

    def test_only_linked_objects_count(self):
        with tempfile.TemporaryDirectory() as directory:
            build = pathlib.Path(directory)
            unit = build / "CMakeFiles" / "anthracite.dir"
            unit.mkdir(parents=True)
            (unit / "old_dats.c.o").write_text("")
            (unit / "link.txt").write_text("clang -O2 @CMakeFiles/anthracite.dir/objects1.rsp -o anthracite\n")
            (unit / "objects1.rsp").write_text("CMakeFiles/a.dir/a_dats.c.o CMakeFiles/a.dir/b_dats.c.o\n")
            self.assertEqual([p.name for p in gate.linked_objects(build)], ["a_dats.c.o", "b_dats.c.o"])

    def test_source_of_an_object(self):
        stems = {"workers": ["src/core_runtime/kernel/workers.dats", "src/ui_workspace/workers/workers.dats"],
                 "font": ["src/data_font/font.dats"]}
        self.assertEqual(gate.source_of("x/kernel_workers_dats.c.o", stems), "src/core_runtime/kernel/workers.dats")
        self.assertEqual(gate.source_of("x/workers_dats.c.o", stems), "src/ui_workspace/workers/workers.dats")
        self.assertIsNone(gate.source_of("x/generated.c.o", stems))


if __name__ == "__main__":
    unittest.main()
