#!/usr/bin/env python3
"""Transitive dependency file for one ATS compile step.

`patsopt --depgen` lists only the files a source names itself, not the ones
those files staload or include in turn. A changed .sats two levels down then
leaves the generated C stale, and an incremental build reports success on code
that no longer typechecks. This follows the whole staload/#include closure.

  ats_depfile.py OUTPUT SOURCE [INCLUDE_DIR ...]

Writes a Make depfile on stdout: "OUTPUT: dep dep ...". A name is resolved the
way patsopt resolves it: first beside the file that names it, then in each
include directory in order. Names outside the tree (prelude, share/) that
resolve nowhere are skipped.
"""
import os
import re
import sys

IMPORT_RE = re.compile(r'(?:#[ \t]*include|staload|dynload)[^\n"]*"([^"]+\.(?:sats|hats|dats|cats))"')
COMMENT_RE = re.compile(r'\(\*.*?\*\)|//[^\n]*', re.S)


def resolve(importer, name, includes):
    for base in [os.path.dirname(importer)] + includes:
        path = os.path.normpath(os.path.join(base, name))
        if os.path.isfile(path):
            return path
    return None


def closure(source, includes):
    seen = set()
    stack = [os.path.abspath(source)]
    while stack:
        path = stack.pop()
        if path in seen:
            continue
        seen.add(path)
        with open(path, encoding="utf-8", errors="replace") as handle:
            text = COMMENT_RE.sub(" ", handle.read())
        for name in IMPORT_RE.findall(text):
            dep = resolve(path, name, includes)
            if dep is not None and dep not in seen:
                stack.append(dep)
    return sorted(seen)


def escape(path):
    return path.replace(" ", "\\ ")


def main(argv):
    if len(argv) < 3:
        sys.stderr.write("usage: ats_depfile.py OUTPUT SOURCE [INCLUDE_DIR ...]\n")
        return 2
    output, source = argv[1], argv[2]
    includes = [os.path.abspath(d) for d in argv[3:]]
    deps = closure(source, includes)
    sys.stdout.write(escape(output) + ": " + " \\\n  ".join(escape(d) for d in deps) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
