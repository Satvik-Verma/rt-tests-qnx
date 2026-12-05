"""Plot cyclictest -h histograms from results/runs/*hist*.txt into results/img/*.png (matplotlib)."""
import glob, os, re, sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

here = os.path.dirname(os.path.abspath(__file__))
runs = os.path.join(here, "..", "results", "runs")
img = os.path.join(here, "..", "results", "img")
os.makedirs(img, exist_ok=True)
for path in sorted(glob.glob(os.path.join(runs, "*hist*.txt"))):
    rows, over = [], None
    for line in open(path):
        m = re.match(r"^(\d{6})((?:\s+\d{6})+)\s*$", line)
        if m:
            rows.append((int(m.group(1)), [int(x) for x in m.group(2).split()]))
        m = re.match(r"^# Histogram Overflows:\s+(.*)$", line)
        if m:
            over = [int(x) for x in m.group(1).split()]
    if not rows:
        continue
    n = len(rows[0][1])
    fig, ax = plt.subplots(figsize=(7, 3.2), dpi=110)
    for t in range(n):
        xs = [r[0] for r in rows if r[1][t]]
        ys = [r[1][t] for r in rows if r[1][t]]
        label = f"thread {t}" + (f" ({over[t]} samples over 200 us)" if over else "")
        ax.step(xs, ys, where="mid", label=label)
    ax.set_yscale("log")
    ax.set_xlabel("latency (us), 1 us buckets up to 200 us")
    ax.set_ylabel("samples (log)")
    name = os.path.basename(path)[:-4]
    ax.set_title(name + "  (QEMU, no KVM, 100 us tick)", fontsize=9)
    ax.legend(fontsize=8)
    fig.tight_layout()
    out = os.path.join(img, name + ".png")
    fig.savefig(out)
    plt.close(fig)
    print(out, os.path.getsize(out))
