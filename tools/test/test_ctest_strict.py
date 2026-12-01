#!/usr/bin/env python3
"""Rules of ctest_strict.py over a canned CTest JUnit report (no CTest run)."""

import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ctest_strict  # noqa: E402

REPORT = """<?xml version="1.0" encoding="UTF-8"?>
<testsuite name="t" tests="5" failures="0" disabled="0" skipped="4">
  <testcase name="ok" status="run"><properties/><system-out>fine</system-out></testcase>
  <testcase name="busy_perf" status="notrun"><skipped message="SKIP_RETURN_CODE=77"/>
    <properties><property name="cmake_labels" value="perf"/></properties>
    <system-out>SKIP: machine busy (loadavg)
</system-out></testcase>
  <testcase name="display_perf" status="notrun"><skipped message="SKIP_RETURN_CODE=77"/>
    <properties><property name="cmake_labels" value="perf"/></properties>
    <system-out>SKIP: no X display
</system-out></testcase>
  <testcase name="busy_graphics" status="notrun"><skipped message="SKIP_RETURN_CODE=77"/>
    <properties><property name="cmake_labels" value="graphics;tsan"/></properties>
    <system-out>SKIP: machine busy
</system-out></testcase>
  <testcase name="workers" status="notrun"><skipped message="SKIP_RETURN_CODE=77"/>
    <properties><property name="cmake_labels" value="runtime;tsan"/></properties>
    <system-out>event=kernel_stress status=skipped reason=no_workers
</system-out></testcase>
</testsuite>
"""


class CtestStrictRules(unittest.TestCase):
    def setUp(self):
        handle, self.path = tempfile.mkstemp(suffix=".xml")
        with os.fdopen(handle, "w") as out:
            out.write(REPORT)
        self.cases = ctest_strict.skipped_cases(self.path)

    def tearDown(self):
        os.remove(self.path)

    def names(self, rows):
        return sorted(name for name, _ in rows)

    def test_reads_only_skipped_cases(self):
        self.assertEqual(sorted(name for name, _, _ in self.cases),
                         ["busy_graphics", "busy_perf", "display_perf", "workers"])

    def test_strict_by_default(self):
        failing, deferred, accepted = ctest_strict.classify(self.cases, None, False)
        self.assertEqual(len(failing), 4)
        self.assertEqual((deferred, accepted), ([], []))

    def test_full_run_defers_only_busy_perf(self):
        failing, deferred, _ = ctest_strict.classify(self.cases, None, True)
        self.assertEqual(self.names(deferred), ["busy_perf"])
        self.assertEqual(self.names(failing), ["busy_graphics", "display_perf", "workers"])

    def test_allow_list(self):
        allow = ctest_strict.allowed_names("workers, display_perf")
        failing, _, accepted = ctest_strict.classify(self.cases, allow, False)
        self.assertEqual(self.names(accepted), ["display_perf", "workers"])
        self.assertEqual(self.names(failing), ["busy_graphics", "busy_perf"])

    def test_allow_all_and_empty(self):
        self.assertEqual(ctest_strict.allowed_names("all"), "all")
        self.assertIsNone(ctest_strict.allowed_names(""))
        self.assertIsNone(ctest_strict.allowed_names(None))
        failing, _, accepted = ctest_strict.classify(self.cases, "all", False)
        self.assertEqual((failing, len(accepted)), ([], 4))

    def test_reason_is_the_skip_line(self):
        reasons = dict((n, ctest_strict.reason_of(o)) for n, _, o in self.cases)
        self.assertEqual(reasons["busy_perf"], "SKIP: machine busy (loadavg)")
        self.assertEqual(reasons["workers"], "event=kernel_stress status=skipped reason=no_workers")


if __name__ == "__main__":
    unittest.main()
