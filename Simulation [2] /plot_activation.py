"""
plot_activation.py  —  AOC-spezifische Kennzahlen der Aktivierung mit Pickprüfung.

Erzeugt zwei Grafiken aus results.csv:

  active_count_convergence
      Mittlere Anzahl gleichzeitig aktiver Objekte pro Schritt (Spalte avg_active).
      Da vor jeder Aktivierung die ACC-Pickformel (K_P/(K_P+f))^2 geprueft wird,
      koennen abgelehnte Versuche Slots leer lassen; die Aktivzahl schwankt daher
      unter NUM_ACTIVE. Referenzlinie bei NUM_ACTIVE = 50.

  activation_reject_rate_convergence
      Mittlerer Anteil der pro Intervall abgelehnten Aktivierungsversuche
      (Spalte activation_reject_rate). Steigt, wenn die Cluster geordneter werden
      und passende Aufnahmestellen seltener zufaellig getroffen werden.

Beide Kennzahlen betreffen ausschliesslich AOC; ACC-Zeilen lassen die Spalten leer.
Jeweils Mittelwert +- Standardabweichung ueber alle Seeds. Schritt 0 wird
ausgelassen (kein abgeschlossenes Messintervall).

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

NUM_ACTIVE = 50  # entspricht Shared.pde

# ── Daten laden (nur AOC, nur nicht-leere Zellen) ─────────────────────────
active_by_step = defaultdict(list)   # step -> [avg_active ueber Seeds]
reject_by_step = defaultdict(list)   # step -> [activation_reject_rate ueber Seeds]

with open(CSV_PATH, newline="") as f:
    reader = csv.DictReader(f)
    for col in ("avg_active", "activation_reject_rate"):
        if col not in reader.fieldnames:
            raise SystemExit("Spalte '%s' fehlt in results.csv (Batchlauf mit v2 noetig)" % col)
    for row in reader:
        if row["algorithm"] != "AOC":
            continue
        step = int(row["step"])
        if step == 0:
            continue  # Schritt 0 hat kein Messintervall
        a = row["avg_active"].strip()
        r = row["activation_reject_rate"].strip()
        if a:
            active_by_step[step].append(float(a))
        if r:
            reject_by_step[step].append(float(r))

if not active_by_step:
    raise SystemExit("Keine AOC-Aktivierungsdaten in results.csv gefunden.")

# ── Stil (konsistent mit den uebrigen Skripten) ───────────────────────────
plt.rcParams.update({
    "font.family":    "serif",
    "font.size":      11,
    "axes.linewidth": 0.8,
    "axes.grid":      True,
    "grid.alpha":     0.3,
    "grid.linewidth": 0.5,
})

AOC_COLOR = "#c0522b"


def mean_std_series(data_by_step):
    steps = sorted(data_by_step.keys())
    means, stds = [], []
    for s in steps:
        vals = data_by_step[s]
        m  = sum(vals) / len(vals)
        sd = math.sqrt(sum((x - m) ** 2 for x in vals) / len(vals))
        means.append(m)
        stds.append(sd)
    return steps, means, stds


def thousands(ax):
    ax.xaxis.set_major_formatter(
        mticker.FuncFormatter(lambda x, _: f"{int(x):,}".replace(",", ".")))


def save(fig, name):
    path = os.path.join(OUT_DIR, name + ".pdf")
    fig.savefig(path, dpi=200, bbox_inches="tight")
    fig.savefig(path.replace(".pdf", ".png"), dpi=200, bbox_inches="tight")
    plt.close(fig)
    print("Gespeichert: " + path)


# ══════════════════════════════════════════════════════════════════════════
# Grafik 1: Mittlere Anzahl aktiver Objekte
# ══════════════════════════════════════════════════════════════════════════
steps, means, stds = mean_std_series(active_by_step)
upper = [m + sd for m, sd in zip(means, stds)]
lower = [m - sd for m, sd in zip(means, stds)]

fig, ax = plt.subplots(figsize=(7, 4))
ax.fill_between(steps, lower, upper, color=AOC_COLOR, alpha=0.15)
ax.plot(steps, means, color=AOC_COLOR, linewidth=1.8, label="AOC – aktive Objekte")
ax.axhline(NUM_ACTIVE, color="black", linewidth=0.8, linestyle=":",
           label=f"NUM_ACTIVE = {NUM_ACTIVE}")
ax.set_xlabel("Schritt")
ax.set_ylabel("Mittlere Anzahl aktiver Objekte")
ax.set_xlim(0, max(steps))
ax.set_ylim(top=NUM_ACTIVE + 1)
thousands(ax)
ax.legend(framealpha=0.9)
fig.tight_layout()
save(fig, "active_count_convergence")

# ══════════════════════════════════════════════════════════════════════════
# Grafik 2: Ablehnungsrate der Aktivierung (Pickpruefung)
# ══════════════════════════════════════════════════════════════════════════
steps, means, stds = mean_std_series(reject_by_step)
upper = [min(1.0, m + sd) for m, sd in zip(means, stds)]
lower = [max(0.0, m - sd) for m, sd in zip(means, stds)]

fig, ax = plt.subplots(figsize=(7, 4))
ax.fill_between(steps, lower, upper, color=AOC_COLOR, alpha=0.15)
ax.plot(steps, means, color=AOC_COLOR, linewidth=1.8,
        label="AOC – Ablehnungsrate")
ax.set_xlabel("Schritt")
ax.set_ylabel("Anteil abgelehnter Aktivierungsversuche")
ax.set_xlim(0, max(steps))
ax.set_ylim(0, 1)
thousands(ax)
ax.legend(framealpha=0.9)
fig.tight_layout()
save(fig, "activation_reject_rate_convergence")
