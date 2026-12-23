"""Edits interleaved with partial drains keep the visual rows equal to a fresh full wrap.

Usage: edit_wrap_driver.py EDIT_WRAP_CONTRACTS [SEED ...]

Writes a mixed Markdown note (paragraphs with Turkish and Arabic text, headings, a table,
ordered and task lists, a fenced code block, a callout, a quote) and runs the contract
binary with seeded random edit sequences: once on the main thread only
(ANTHRACITE_PARALLEL_WRAP=0) and with 1, 3 and 8 workers, the last two with random worker
timing. Every run compares against the same sequential oracle (a fresh full wrap), so
parallel equals sequential. Exit 77 (skip) without an X display.
"""
import os
import subprocess
import sys
import struct
import tempfile
import zlib
from pathlib import Path

SEEDS = ["11", "4242", "90001"]
STEPS = "120"
# The seeds and steps of the note of folded owners (BUG-063: 3 and 4 left a height of 0).
FOLDED_SEEDS = ["3", "4", "7", "21"]
FOLDED_STEPS = "40"
MODES = [("0", "1", "0"), ("1", "1", "0"), ("1", "3", "1"), ("1", "8", "1")]

PARAGRAPH = ("Uzun bir paragraf satırı **kalın** ve *eğik* sözcüklerle [[not|bağlantı]] içerir; "
             "sarma birden çok görsel satır üretmelidir ki karşılaştırma anlamlı olsun, çğıöşü.")


def note():
    parts = ["# Başlık", "", PARAGRAPH, "", "## Tablo", "",
             "| ad | değer | açıklama |", "|---|---:|---|"]
    parts += [f"| satır {i} | {i * 7} | hücre metni {i} biraz uzun olabilir |" for i in range(6)]
    parts += ["", "1. birinci madde", "2. ikinci madde uzun " + PARAGRAPH, "3. üçüncü", "",
              "- [ ] görev bir", "- [x] görev iki", "", "```python", "def f(x):",
              "    return x * 2  # yorum", "```", "", "> [!note] Not başlığı", "> " + PARAGRAPH,
              "", "> alıntı satırı " + PARAGRAPH, "", "مرحبا بالعالم هذا سطر عربي للاختبار", ""]
    # Consecutive lines of equal length that differ in one letter: after a line is inserted or
    # removed above them, a line meets an old line of the same length but other bytes.
    parts += [f"Eşit uzunlukta satır {c}: bu satırların hepsi aynı uzunluktadır ve birbirine benzer." for c in "ABCDEFGH"]
    parts += [""] + [f"- madde {c}: aynı uzunlukta liste maddesi" for c in "KLMNOP"] + [""]
    # Nodes with their own heights (images, embeds, math) and the lines next to them.
    parts += ["Resim öncesi satır.", "![resim](resim.png)", "Resim sonrası satır.", "",
              "![küçük|120](resim.png)", "", "Gömülü not:", "![[hedef]]", "", "![[resim.png]]", "",
              "![[resim.png|80]]", "", "- ![](resim.png) listede resim", "- [ ] ![[hedef]] görevde gömü",
              "", "Satır içi $x^2 + y$ matematik ve ![[hedef]] satır içi gömü.", "",
              "$$", "a = b + c", "$$", "", "$$x = 1$$", "", "Z $y$ satır içi matematik, blok matematiğe döner.", "",
              "> [!tip] Gömülü çağrı", "> ![](resim.png)", ""]
    for i in range(30):
        parts += [f"### Bölüm {i}" if i % 6 == 0 else f"Satır {i}: " + PARAGRAPH[: 40 + 13 * (i % 9)], ""]
    return "\n".join(parts) + "\n"


def folded_note():
    """Blocks a node of which starts on a line that folds away and ends on one that does not."""
    return "\n".join(f"sahip {i}\n  | a | b |\n|---|---|\n| 1 | 2 |\n\nliste sahibi {i}\n  - ic {i}\n- dis {i}\n\n"
                     f"duz satir {i}\n" for i in range(3)) + "\n"


def png(width, height):
    """A small opaque RGB image (filter byte 0 per row)."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    rows = b"".join(b"\x00" + b"".join(bytes((x * 7 % 256, y * 9 % 256, 128)) for x in range(width))
                    for y in range(height))
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


def run(binary, path, seed, steps, mode):
    """One run of the contract; its exit code, its failure lines printed."""
    parallel, workers, jitter = mode
    # LP_NUM_THREADS=0: llvmpipe rasterizes on the calling thread. Its threaded fence
    # wait reads the fence count without the fence mutex and then destroys the mutex
    # a raster thread may still hold (lp_fence_destroy after each glReadPixels), which
    # TSan reports as a race inside Mesa. Our worker pool is not affected.
    env = dict(os.environ, ANTHRACITE_PARALLEL_WRAP=parallel, ANTHRACITE_WORKERS=workers,
               ANTHRACITE_THREAD_JITTER=jitter, LP_NUM_THREADS="0")
    result = subprocess.run([binary, str(path), seed, steps], env=env, capture_output=True,
                            text=True, timeout=900)
    if result.returncode == 77:
        return 77
    lines = result.stdout.splitlines()
    summary = [l for l in lines if l.startswith("event=edit_wrap_contracts")]
    print(f"note={path.name} seed={seed} parallel={parallel} workers={workers} jitter={jitter} "
          f"rc={result.returncode} {summary[-1] if summary else 'no output'}")
    if result.returncode != 0:
        # Every diagnostic line of the contract (failure, layout mismatch and its parts,
        # checkpoint, line cursor), not only the failure summary of each step.
        print("\n".join(l for l in lines if l.startswith("event=edit_wrap_")
                         and not l.startswith("event=edit_wrap_contracts"))[-6000:])
        print(result.stderr[-2000:])
    return result.returncode


def main():
    binary = sys.argv[1]
    seeds = sys.argv[2:] or SEEDS
    failures = 0
    with tempfile.TemporaryDirectory(prefix="anthracite-edit-wrap-") as root:
        path, folded = Path(root) / "edit.md", Path(root) / "katli.md"
        path.write_text(note(), encoding="utf-8")
        folded.write_text(folded_note(), encoding="utf-8")
        (Path(root) / "hedef.md").write_text("# Hedef\n\nGömülen notun metni.\n", encoding="utf-8")
        (Path(root) / "resim.png").write_bytes(png(48, 32))
        runs = [(folded, seed, FOLDED_STEPS, MODES[0]) for seed in sys.argv[2:] or FOLDED_SEEDS]
        runs += [(path, seed, STEPS, mode) for seed in seeds for mode in MODES]
        for one in runs:
            code = run(binary, *one)
            if code == 77:
                print("SKIP: no X display")
                return 77
            failures += code != 0
    print(f"edit_wrap_driver failures={failures}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
