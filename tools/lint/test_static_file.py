"""The rules of static_file.py on small made-up programs."""
import pathlib
import struct
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import static_file  # noqa: E402

SOURCE = pathlib.Path("/home/someone/anthracite")


def program(*kinds, after=b""):
    head = b"\x7fELF\x02\x01" + bytes(26) + struct.pack("<QQIHHH", 64, 0, 0, 64, 56, len(kinds)) + bytes(6)
    return head + b"".join(struct.pack("<I", k) + bytes(52) for k in kinds) + after


class Rules(unittest.TestCase):
    def codes(self, data):
        return [error.split()[0] for error in static_file.check(data, SOURCE)]

    def test_static(self):
        self.assertEqual(self.codes(program(1, 1, 7, after=b"/etc/fonts GLIBC_ /home/someone/notes")), [])

    def test_no_program(self):
        for data in (b"", b"#!/bin/sh\n" + bytes(80), program(1)[:100], b"\x7fELF\x01" + program(1)[5:]):
            self.assertEqual(self.codes(data), ["F001"])

    def test_loader_and_dynamic(self):
        self.assertEqual(self.codes(program(1, static_file.PT_INTERP)), ["F002"])
        self.assertEqual(self.codes(program(static_file.PT_DYNAMIC, 1)), ["F002"])
        self.assertEqual(self.codes(program(static_file.PT_DYNAMIC, static_file.PT_INTERP)), ["F002", "F002"])

    def test_glibc(self):
        self.assertEqual(self.codes(program(1, after=b"\0GLIBC_2.34\0")), ["F003"])

    def test_source_path(self):
        found = static_file.check(program(1, after=b"\0/home/someone/anthracite/build/unicode18.bin\0rest"), SOURCE)
        self.assertEqual(found, ["F004 it holds /home/someone/anthracite/build/unicode18.bin"])


if __name__ == "__main__":
    unittest.main()
