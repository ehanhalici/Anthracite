#!/usr/bin/env python3
"""Run CTest and fail when a test was skipped (exit 77, SKIP_RETURN_CODE).

CTest counts a skipped test as a success, so a missing display, missing hardware
counters or a busy machine could hide a whole test family. This wrapper runs CTest
with a JUnit report, lists every skipped test by name with the first line of its
output, and exits non-zero when any skip is not accepted.

Accepted skips:
  * ANTHRACITE_ALLOW_SKIPS=all, or a comma separated list of test names: the developer
    accepts these skips explicitly (they are still listed). Unset means strict.
  * --defer-busy-perf (the full `check` run): a test labelled `perf` that skipped because
    the machine was busy ("SKIP: machine busy ...") is deferred, not accepted: a scaling
    measurement on a loaded machine is noise, and the full run loads the machine itself.
    Such tests are required in the serial perf run (`check-perf`: ctest -L perf -j1),
    which never passes this flag. A perf test skipped for any other reason (no display,
    no hardware counters) still fails here.

Usage: ctest_strict.py --ctest CTEST --build-dir DIR [--defer-busy-perf] [-- CTEST ARGS...]
Exit: CTest's own non-zero status when tests failed, 3 when only unaccepted skips remain,
0 otherwise. The summary line is `event=ctest_strict status=ok|failed skipped=N ...`.
"""

import argparse
import os
import subprocess
import sys
import xml.etree.ElementTree as ET

SKIP_EXIT = 3
BUSY_MARK = "SKIP: machine busy"
PERF_LABEL = "perf"
ALLOW_ENV = "ANTHRACITE_ALLOW_SKIPS"


def skipped_cases(junit_path):
    """(name, labels, output) for every test the JUnit report marks as skipped."""
    root = ET.parse(junit_path).getroot()
    cases = []
    for case in root.iter("testcase"):
        if case.find("skipped") is None:
            continue
        labels = []
        for prop in case.iter("property"):
            if prop.get("name") == "cmake_labels":
                labels = [label for label in (prop.get("value") or "").split(";") if label]
        out = case.find("system-out")
        cases.append((case.get("name"), labels, (out.text or "") if out is not None else ""))
    return cases


def allowed_names(value):
    """None: nothing allowed; "all": everything; otherwise the set of named tests."""
    if value is None or value.strip() == "":
        return None
    if value.strip() == "all":
        return "all"
    return {name.strip() for name in value.split(",") if name.strip()}


def reason_of(output):
    """The first SKIP line the test printed, or its first non-empty line."""
    lines = [line.strip() for line in output.splitlines() if line.strip()]
    for line in lines:
        if line.startswith("SKIP") or "status=skipped" in line:
            return line
    return lines[0] if lines else "(no output)"


def classify(cases, allow, defer_busy_perf):
    """Split skips into (failing, deferred, accepted) lists of (name, reason)."""
    failing, deferred, accepted = [], [], []
    for name, labels, output in cases:
        reason = reason_of(output)
        if allow == "all" or (allow is not None and name in allow):
            accepted.append((name, reason))
        elif defer_busy_perf and PERF_LABEL in labels and BUSY_MARK in output:
            deferred.append((name, reason))
        else:
            failing.append((name, reason))
    return failing, deferred, accepted


def report(failing, deferred, accepted):
    for title, rows in (
        ("Skipped tests (fail the run)", failing),
        ("Skipped perf tests deferred to the serial perf run (check-perf)", deferred),
        (f"Skipped tests accepted by {ALLOW_ENV}", accepted),
    ):
        if rows:
            print(f"{title}:")
            for name, reason in rows:
                print(f"  {name}: {reason}")


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--ctest", required=True)
    parser.add_argument("--build-dir", required=True)
    parser.add_argument("--defer-busy-perf", action="store_true")
    parser.add_argument("ctest_args", nargs="*")
    args = parser.parse_args(argv)
    junit = os.path.join(args.build_dir, "Testing", "ctest_strict.xml")
    if os.path.exists(junit):
        os.remove(junit)
    rc = subprocess.call([args.ctest, "--output-junit", junit] + args.ctest_args,
                         cwd=args.build_dir)
    if not os.path.exists(junit):
        print(f"event=ctest_strict status=failed reason=no_report ctest_exit={rc}")
        return rc if rc != 0 else 1
    cases = skipped_cases(junit)
    failing, deferred, accepted = classify(cases, allowed_names(os.environ.get(ALLOW_ENV)),
                                           args.defer_busy_perf)
    report(failing, deferred, accepted)
    status = "ok" if rc == 0 and not failing else "failed"
    print(f"event=ctest_strict status={status} ctest_exit={rc} skipped={len(cases)} "
          f"failing_skips={len(failing)} deferred={len(deferred)} accepted={len(accepted)}")
    if rc != 0:
        return rc
    return SKIP_EXIT if failing else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
