# generate_plots.py — erstellt mit Unterstützung von Claude (Anthropic).
import csv, math, os
from collections import defaultdict
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.ticker as mticker

CSV_PATH  = os.path.join(os.path.dirname(os.path.abspath(__file__)), "results.csv")
OUT_DIR   = os.path.join(os.path.dirname(os.path.abspath(__file__)), "figures")
os.makedirs(OUT_DIR, exist_ok=True)

# ── Konnektivitätsvarianten der Clusterdefinition ─────────────────────────
# Die Simulation loggt beide Definitionen parallel (jeweils Mindestgröße 4):
#   ari_vn    -> von Neumann (N4)
#   ari_moore -> Moore (N8)
# Dieses Skript wertet immer beide aus und erzeugt drei ARI-Konvergenzgrafiken:
#   ari_convergence_vn          nur von Neumann
#   ari_convergence_moore       nur Moore
#   ari_convergence_comparison  beide Definitionen übereinandergelegt
CONNS      = ["vn", "moore"]
CONN_LABEL = {"vn": "von Neumann (N4)", "moore": "Moore (N8)"}

# ── Daten laden ───────────────────────────────────────────────────────────
# by_conn[conn][algo][step] -> Liste der ARI-Werte über alle Seeds
by_conn = {c: defaultdict(lambda: defaultdict(list)) for c in CONNS}

with open(CSV_PATH, newline="") as f:
    reader = csv.DictReader(f)
    fields = reader.fieldnames
    if all(("ari_" + c) in fields for c in CONNS):
        ari_cols = {c: "ari_" + c for c in CONNS}
        legacy   = False
    elif "ari" in fields:
        # Altes CSV-Schema (nur Moore, ohne Mindestgröße): beide Varianten
        # zeigen dieselbe Spalte, damit die Skripte lauffähig bleiben.
        ari_cols = {c: "ari" for c in CONNS}
        legacy   = True
        print("WARNUNG: results.csv nutzt das alte Schema (Spalte 'ari'). "
              "vn und moore sind daher identisch. Batchlauf neu ausführen.")
    else:
        raise SystemExit("results.csv enthält weder 'ari_vn'/'ari_moore' noch 'ari'")

    for row in reader:
        algo = row["algorithm"]
        step = int(row["step"])
        for c in CONNS:
            by_conn[c][algo][step].append(float(row[ari_cols[c]]))

steps      = sorted(by_conn["moore"]["ACC"].keys())
FINAL_STEP = max(steps)  # letzter geloggter Step des Batchlaufs

def band(vals):
    n = len(vals)
    m = sum(vals) / n
    std = math.sqrt(sum((x - m) ** 2 for x in vals) / n)
    return m, std

def mean_std_series(d, algo):
    """Mittelwert- und Std-Reihe über alle Seeds je Schritt."""
    means, stds = [], []
    for st in steps:
        m, sd = band(d[algo][st])
        means.append(m); stds.append(sd)
    return means, stds

def save(fig, name):
    path = os.path.join(OUT_DIR, name + ".pdf")
    fig.savefig(path, dpi=200, bbox_inches="tight")
    fig.savefig(path.replace(".pdf", ".png"), dpi=200, bbox_inches="tight")
    plt.close(fig)
    print("Gespeichert: " + path)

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

# ══════════════════════════════════════════════════════════════════════════
# Grafik 1a/1b: ARI-Konvergenz je Konnektivitätsdefinition
#   Mittelwert über alle Seeds, Band = ±1 Standardabweichung
# ══════════════════════════════════════════════════════════════════════════
def axis_style(ax):
    ax.set_xlabel("Schritt")
    ax.set_ylabel("Adjusted Rand Index (ARI)")
    ax.set_xlim(0, max(steps))
    ax.set_ylim(-0.05, 1.0)
    ax.xaxis.set_major_formatter(
        mticker.FuncFormatter(lambda x, _: f"{int(x):,}".replace(",", ".")))

for conn in CONNS:
    fig, ax = plt.subplots(figsize=(7, 4))
    for algo in ["ACC", "AOC"]:
        means, stds = mean_std_series(by_conn[conn], algo)
        upper = [m + sd for m, sd in zip(means, stds)]
        lower = [max(0, m - sd) for m, sd in zip(means, stds)]
        ax.fill_between(steps, lower, upper, color=COLORS[algo], alpha=0.15)
        ax.plot(steps, means, color=COLORS[algo], linewidth=1.8, label=algo)
    ax.set_title("Clusterdefinition: " + CONN_LABEL[conn] + ", Mindestgröße 4",
                 fontsize=11)
    axis_style(ax)
    ax.legend(framealpha=0.9)
    fig.tight_layout()
    save(fig, "ari_convergence_" + conn)

# ══════════════════════════════════════════════════════════════════════════
# Grafik 1c: Direktvergleich beider Konnektivitätsdefinitionen
#   Farbe = Algorithmus, Linienart = Definition.
#   Ohne Streubänder, da vier überlagerte Bänder unlesbar würden.
# ══════════════════════════════════════════════════════════════════════════
LINESTYLE = {"vn": (0, (5, 2)), "moore": "solid"}

fig, ax = plt.subplots(figsize=(7, 4))
for algo in ["ACC", "AOC"]:
    for conn in CONNS:
        means, _ = mean_std_series(by_conn[conn], algo)
        ax.plot(steps, means,
                color=COLORS[algo], linestyle=LINESTYLE[conn], linewidth=1.8,
                label=f"{algo} – {CONN_LABEL[conn]}")
axis_style(ax)
ax.legend(framealpha=0.9, fontsize=9)
fig.tight_layout()
save(fig, "ari_convergence_comparison")

# ══════════════════════════════════════════════════════════════════════════
# Grafik 2: ARI-Verteilung im Endzustand, je Algorithmus und Definition
#   Ergibt ari_distribution_{acc,aoc}_{vn,moore}
# ══════════════════════════════════════════════════════════════════════════
n_bins    = 25
MEAN_LINE = {"ACC": "#c0522b", "AOC": "#2c6fad"}   # Kontrastfarbe zum Balken

for conn in CONNS:
    for algo in ["ACC", "AOC"]:
        vals = by_conn[conn][algo][FINAL_STEP]
        fig, ax = plt.subplots(figsize=(7, 4))
        ax.hist(vals, bins=n_bins, range=(0, 1),
                color=COLORS[algo], edgecolor="white", linewidth=0.4, alpha=0.85)
        mean_val = sum(vals) / len(vals)
        ax.axvline(mean_val, color=MEAN_LINE[algo], linewidth=1.4, linestyle="--",
                   label=f"Mittelwert = {mean_val:.3f}")
        ax.set_xlabel(f"Finaler ARI (Schritt {FINAL_STEP:,})".replace(",", "."))
        ax.set_ylabel("Anzahl Läufe")
        ax.set_xlim(0, 1)
        ax.set_title(f"{algo} – Clusterdefinition: {CONN_LABEL[conn]}, Mindestgröße 4",
                     fontsize=11)
        ax.legend(framealpha=0.9)
        fig.tight_layout()
        save(fig, f"ari_distribution_{algo.lower()}_{conn}")

# ══════════════════════════════════════════════════════════════════════════
# Grafik 3: Aktivität — tragende Ameisen (ACC) und bewegte Objekte (AOC)
# ══════════════════════════════════════════════════════════════════════════
by_activity = defaultdict(lambda: defaultdict(list))

with open(CSV_PATH, newline="") as f:
    for row in csv.DictReader(f):
        try:
            algo     = row["algorithm"]
            step     = int(row["step"])
            activity = float(row["activity"])
            by_activity[algo][step].append(activity)
        except:
            pass

fig, ax = plt.subplots(figsize=(7, 4))

labels = {"ACC": "Tragende Ameisen (ACC)", "AOC": "Aktive, nicht abgesetzte Objekte (AOC)"}
for algo in ["ACC", "AOC"]:
    means, stds = [], []
    for s in steps:
        if s not in by_activity[algo]: continue
        vals = by_activity[algo][s]
        m    = sum(vals) / len(vals)
        sd   = math.sqrt(sum((x - m) ** 2 for x in vals) / len(vals))
        means.append(m)
        stds.append(sd)
    s_vals = [s for s in steps if s in by_activity[algo]]
    upper  = [m + sd for m, sd in zip(means, stds)]
    lower  = [max(0, m - sd) for m, sd in zip(means, stds)]
    color  = COLORS[algo]
    ax.fill_between(s_vals, lower, upper, color=color, alpha=0.15)
    ax.plot(s_vals, means, color=color, linewidth=1.8, label=labels[algo])

ax.set_xlabel("Schritt")
ax.set_ylabel("Mittlere Aktivität")
ax.set_xlim(0, max(steps))
ax.set_ylim(0, None)
ax.xaxis.set_major_formatter(mticker.FuncFormatter(lambda x, _: f"{int(x):,}".replace(",", ".")))
ax.legend(framealpha=0.9)
fig.tight_layout()
save(fig, "activity_convergence")
