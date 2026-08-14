"""
plot_carry_duration.py
Mittlere Tragezeit (ACC) bzw. aktive Dauer (AOC) über den Simulationsverlauf.

Erstellt mit Unterstützung von Claude (Anthropic).
"""

import os

import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
import matplotlib as mpl

# ── Daten laden ──────────────────────────────────────────────────────────────
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
CSV_PATH   = os.path.join(SCRIPT_DIR, "results.csv")
OUT_DIR    = os.path.join(SCRIPT_DIR, "figures")
os.makedirs(OUT_DIR, exist_ok=True)

df = pd.read_csv(CSV_PATH)

acc = df[df["algorithm"] == "ACC"].copy()
aoc = df[df["algorithm"] == "AOC"].copy()

acc = acc.rename(columns={"avg_carry_duration": "duration"})
aoc = aoc.rename(columns={"avg_active_duration": "duration"})

# Schritt 0 hat keine abgeschlossenen Ereignisse
acc = acc[acc["step"] > 0]
aoc = aoc[aoc["step"] > 0]

# ── Mittelwert und Standardabweichung über alle Seeds ────────────────────────
def agg(df_algo):
    g = df_algo.groupby("step")["duration"]
    return g.mean(), g.std()

acc_mean, acc_std = agg(acc)
aoc_mean, aoc_std = agg(aoc)

steps_acc = acc_mean.index.values
steps_aoc = aoc_mean.index.values

# ── Plot ──────────────────────────────────────────────────────────────────────
mpl.rcParams.update({
    "font.family": "serif",
    "font.size": 11,
    "axes.spines.top": False,
    "axes.spines.right": False,
})

fig, ax = plt.subplots(figsize=(8, 4.5))

color_acc = "#5B8DB8"
color_aoc = "#E07B54"

ax.plot(steps_acc, acc_mean, color=color_acc, linewidth=1.8, label="ACC – Tragezeit (Ameise)")
ax.fill_between(steps_acc,
                acc_mean - acc_std,
                acc_mean + acc_std,
                color=color_acc, alpha=0.18)

ax.plot(steps_aoc, aoc_mean, color=color_aoc, linewidth=1.8, label="AOC – aktive Dauer (Objekt)")
ax.fill_between(steps_aoc,
                aoc_mean - aoc_std,
                aoc_mean + aoc_std,
                color=color_aoc, alpha=0.18)

ax.set_xlabel("Schritt")
ax.set_ylabel("Dauer (Schritte)")
ax.set_title("Mittlere Tragezeit (ACC) und aktive Dauer (AOC)\n"
             r"$\pm$ Standardabweichung über alle Seeds")
ax.legend(frameon=False)
ax.set_xlim(left=0)
ax.set_ylim(bottom=0)

fig.tight_layout()
_out = os.path.join(OUT_DIR, "carry_active_duration")
fig.savefig(_out + ".pdf", dpi=150)
fig.savefig(_out + ".png", dpi=150)
print("Gespeichert:", _out + ".pdf / .png")
