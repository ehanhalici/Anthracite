"""usage: layout_jobs.py INPUTS OUT : split the layout corpus into OUT/chunk_NNNNN.args (three widths a file, a sweep every 25th)."""
import glob, os, sys
src, out = sys.argv[1:3]
files = sorted(glob.glob(src + '/corpus/repo/*.md')) + sorted(glob.glob(src + '/corpus/rand/*.md'))
jobs = []
for k, f in enumerate(files):
    n, rel = os.path.basename(f), os.path.relpath(f, src)
    jobs += [(n, rel, 'all'), (n, rel, '97'), (n, rel, '333')]
    if k % 25 == 0: jobs.append((n + '_sweep', rel, 'sweep'))
for i in range(0, len(jobs), 17):
    open(f'{out}/chunk_{i // 17:05d}.args', 'w').write('\n'.join(' '.join(j) for j in jobs[i:i + 17]))
sys.exit(not jobs)
