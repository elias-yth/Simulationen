"""
plot_seeds.py  —  Clusteranzahl-Verlauf für gewählte Seeds
                   mit Mittelwert ± Std aller Läufe als Hintergrundband.

Aufruf:
    python3 plot_seeds.py 42 100 500
    python3 plot_seeds.py            # zeigt Seeds 42, 43, 44 als Beispiel

Erstellt mit Unterstützung von Claude (Anthropic).
"""

import sys
import csv
import math
import os
from collections import defaultdict
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches

CSV_PATH  = os.path.join(os.path.dirname(os.path.abspath(__file__)), "results.csv")
OUT_DIR   = os.path.join(os.path.dirname(os.path.abspath(__file__)), "figures")
os.makedirs(OUT_DIR, exist_ok=True)

# ── Konnektivitätsvariante der Clusterdefinition ──────────────────────────
# Die Simulation loggt beide Definitionen parallel (jeweils Mindestgröße 4):
#   clusters_vn / ari_vn       -> von Neumann (N4)
#   clusters_moore / ari_moore -> Moore (N8)
# Auswahl über Umgebungsvariable, z. B.:  CONN=vn python3 plot_seeds.py
# Standard ist "moore" (entspricht dem bisherigen Verhalten).
CONN   = os.environ.get("CONN", "moore").lower()
if CONN not in ("vn", "moore"):
    raise SystemExit("CONN muss 'vn' oder 'moore' sein")
SUFFIX = "" if CONN == "moore" else "_vn"

def pick_col(fieldnames, new_name, legacy):
    """Neue Spalte verwenden, sonst auf das alte CSV-Schema zurückfallen."""
    if new_name in fieldnames:
        return new_name
    if legacy in fieldnames:
        return legacy
    raise SystemExit("Spalte '%s' bzw. '%s' fehlt in results.csv" % (new_name, legacy))

# ── Seeds aus Kommandozeile ────────────────────────────────────────────────
selected_seeds = [int(s) for s in sys.argv[1:]] if len(sys.argv) > 1 else [42, 43, 44]

# ── CSV laden ─────────────────────────────────────────────────────────────
by_algo_step  = defaultdict(lambda: defaultdict(list))   # [algo][step] -> [cluster_counts]
seed_data     = defaultdict(lambda: defaultdict(dict))   # [seed][algo][step] -> cluster_count

with open(CSV_PATH, newline="") as f:
    reader    = csv.DictReader(f)
    clust_col = pick_col(reader.fieldnames, "clusters_" + CONN, "spatial_clusters")
    for row in reader:
        algo  = row["algorithm"]
        seed  = int(row["seed"])
        step  = int(row["step"])
        clust = int(row[clust_col])
        by_algo_step[algo][step].append(clust)
        seed_data[seed][algo][step] = clust

# ── Statistiken je Schritt ────────────────────────────────────────────────
def band(vals):
    n = len(vals)
    m = sum(vals) / n
    std = math.sqrt(sum((x - m) ** 2 for x in vals) / n)
    return m, std

steps = sorted(next(iter(by_algo_step.values())).keys())

stats = {}
for algo in ["ACC", "AOC"]:
    means, stds = [], []
    for s in steps:
        m, sd = band(by_algo_step[algo][s])
        means.append(m)
        stds.append(sd)
    stats[algo] = (means, stds)

# ── Farben ────────────────────────────────────────────────────────────────
COLORS = {
    "ACC": "#5b7fa6",
    "AOC": "#c97b4b",
}
BAND_ALPHA = 0.18
NUM_CLUSTERS_TRUE = 4   # ground truth

# ── Plot ──────────────────────────────────────────────────────────────────
fig, axes = plt.subplots(1, 2, figsize=(12, 4.5), sharey=False)
fig.suptitle(
    "Clusteranzahl-Verlauf — Seeds: " + ", ".join(str(s) for s in selected_seeds),
    fontsize=13, y=1.01
)

seed_colors = plt.cm.tab10.colors  # up to 10 seeds in distinct colours

for ax, algo in zip(axes, ["ACC", "AOC"]):
    means, stds = stats[algo]
    steps_arr = steps

    # Mittelwert ± Std Band
    upper = [m + sd for m, sd in zip(means, stds)]
    lower = [max(0, m - sd) for m, sd in zip(means, stds)]
    ax.fill_between(steps_arr, lower, upper,
                    color=COLORS[algo], alpha=BAND_ALPHA, label="Mittelwert ± Std")
    ax.plot(steps_arr, means,
            color=COLORS[algo], linewidth=1.5, linestyle="--", label="Mittelwert")

    # Gewählte Seeds
    for i, seed in enumerate(selected_seeds):
        if algo not in seed_data[seed]:
            continue
        sd_steps = sorted(seed_data[seed][algo].keys())
        sd_vals  = [seed_data[seed][algo][t] for t in sd_steps]
        ax.plot(sd_steps, sd_vals,
                color=seed_colors[i % len(seed_colors)],
                linewidth=1.8, label=f"Seed {seed}")

    # Referenzlinie: echte Clusteranzahl
    ax.axhline(NUM_CLUSTERS_TRUE, color="black", linewidth=0.8,
               linestyle=":", label=f"K = {NUM_CLUSTERS_TRUE}")

    ax.set_title(algo, fontsize=12)
    ax.set_xlabel("Schritt")
    ax.set_ylabel("Räumliche Clusteranzahl")
    ax.legend(fontsize=8, loc="upper right")
    ax.grid(True, alpha=0.3)
    ax.set_xlim(0, max(steps))
    ax.set_ylim(bottom=0)

plt.tight_layout()

out_name = "clusters_seeds_" + "_".join(str(s) for s in selected_seeds) + SUFFIX + ".png"
out_path = os.path.join(OUT_DIR, out_name)
plt.savefig(out_path, dpi=150, bbox_inches="tight")
print(f"Gespeichert: {out_path}")
