"""usage: compare_refs.py DATA RUN TREE : every output of RUN against DATA/ref, byte for byte
(paths and generated C line numbers aside). Exit 1 on any difference, missing or empty set."""
import glob, os, re, sys
data, run, tree = (os.path.realpath(p) for p in sys.argv[1:4])
def norm(path):
    x = open(path, 'rb').read()
    for a, b in ((run + '/in/edits', '@IN@/edits'), (run + '/in', '@IN@'), (data + '/in', '@IN@'), (tree, 'ROOT')):
        x = x.replace(a.encode(), b.encode())
    return re.sub(rb'\.c:(\d+|N)\]', b'.c:N]', x)
bad = 0
for d in ('conf', 'small', 'misc', 'shape', 'ast', 'layout', 'img', 'math'):
    ref = sorted(glob.glob(f'{data}/ref/{d}/*.*')); diff = []; size = 0
    for p in ref:
        q = f'{run}/{d}/{os.path.basename(p)}'
        x = norm(p); size += len(x)
        if not os.path.exists(q) or norm(q) != x: diff.append(q)
    ok = bool(ref) and not diff; bad |= not ok
    print(f'{"AYNI " if ok else "FARK "} {d} dosya={len(ref)} bayt={size} farkli={len(diff)}', *diff[:5])
sys.exit(bad)
