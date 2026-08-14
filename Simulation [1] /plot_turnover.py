"""
plot_turnover.py  —  Turnover-Verlauf für ACC und AOC.

Turnover = abgeschlossene Transporte pro transportierendem Agenten pro Step
(ACC: Drops pro tragender Ameise, AOC: Deaktivierungen pro aktivem Objekt).
Entspricht dem Kehrwert der mittleren Transportdauer.
Mittelwert +- Standardabweichung ueber alle Seeds.

Erstellt mit Unterstützung von Claude (Anthropic).
"""

import csv, math, os
from collections import defaultdict
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.ticker as mticker

CSV_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "results.csv")
OUT_DIR  = os.path.join(os.path.dirname(os.path.abspath(__file__)), "figures")
os.makedirs(OUT_DIR, exist_ok=True)

# ── Daten laden ───────────────────────────────────────────────────────────
by_algo_step = defaultdict(lambda: defaultdict(list))

with open(CSV_PATH, newline="") as f:
    for row in csv.DictReader(f):
        try:
            step = int(row["step"])
            if step == 0:
                continue  # Step 0 hat kein Messintervall
            by_algo_step[row["algorithm"]][step].append(float(row["turnover"]))
        except (KeyError, ValueError):
            continue

if not by_algo_step:
    raise SystemExit("Keine turnover-Daten in results.csv gefunden (alte CSV?)")

# ── Stil ──────────────────────────────────────────────────────────────────
plt.rcParams.update({
    "font.family":    "serif",
    "font.size":      11,
    "axes.linewidth": 0.8,
    "axes.grid":      True,
    "grid.alpha":     0.3,
    "grid.linewidth": 0.5,
})

COLORS = {"ACC": "#2c6fad", "AOC": "#c0522b"}
LABELS = {
    "ACC": "ACC – Drops pro tragender Ameise",
    "AOC": "AOC – Deaktivierungen pro aktivem Objekt",
}

fig, ax = plt.subplots(figsize=(7, 4))

for algo in ["ACC", "AOC"]:
    steps = sorted(by_algo_step[algo].keys())
    means, stds = [], []
    for s in steps:
        vals = by_algo_step[algo][s]
        m  = sum(vals) / len(vals)
        sd = math.sqrt(sum((x - m) ** 2 for x in vals) / len(vals))
        means.append(m)
        stds.append(sd)
    upper = [m + sd for m, sd in zip(means, stds)]
    lower = [max(0, m - sd) for m, sd in zip(means, stds)]
    ax.fill_between(steps, lower, upper, color=COLORS[algo], alpha=0.15)
    ax.plot(steps, means, color=COLORS[algo], linewidth=1.8, label=LABELS[algo])

ax.set_xlabel("Schritt")
ax.set_ylabel("Turnover (1/Schritt)")
ax.set_xlim(0, max(max(by_algo_step[a].keys()) for a in by_algo_step))
ax.set_ylim(0, None)
ax.xaxis.set_major_formatter(mticker.FuncFormatter(lambda x, _: f"{int(x):,}".replace(",", ".")))
ax.legend(framealpha=0.9, fontsize=9)
fig.tight_layout()

path = os.path.join(OUT_DIR, "turnover_convergence.pdf")
fig.savefig(path, dpi=200, bbox_inches="tight")
fig.savefig(path.replace(".pdf", ".png"), dpi=200, bbox_inches="tight")
plt.close(fig)
print(f"Gespeichert: {path}")
