#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Seed-weiser Vergleich ACC vs. AOC anhand der finalen ARI (Moore N8, Schritt 100.000).
Erzeugt drei Grafiken im selben Ordner wie dieses Skript:
    spearman.png   - Rangkorrelation (Musterebene: laufen dieselben Seeds gut/schlecht?)
    wilcoxon.png   - gepaarter Niveauvergleich (Verteilung der Seed-Differenzen)
    tost.png       - Aequivalenztest (Ist der Unterschied praktisch vernachlaessigbar?)

Aufruf:  python3 statistische_tests.py

Erstellt mit Unterstützung von Claude (Anthropic).
"""
import os
import numpy as np
import pandas as pd
from scipy import stats
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

# ---------------------------------------------------------------------------
# Konfiguration
# ---------------------------------------------------------------------------
FINAL_STEP = 100_000          # ausgewerteter Simulationsschritt
METRIC     = "ari_moore"      # verglichene Zielgroesse
DELTA      = 0.05             # Aequivalenzgrenze fuer TOST (SESOI) -- INHALTLICH BEGRUENDEN!
ALPHA      = 0.05             # Signifikanzniveau

HERE  = os.path.dirname(os.path.abspath(__file__))
CSV   = os.path.join(HERE, "results.csv")
LABEL = os.path.basename(HERE)   # z.B. "[1] Simulation"
DISPLAY = {"[1] Simulation": "AOC Grundvariante",
           "[2] Simulation": "AOC mit Pick"}.get(LABEL, LABEL)

EXP = {"[1] Simulation": "exp1", "[2] Simulation": "exp2"}.get(LABEL, "exp")
TEX_FIGURES = os.path.normpath(os.path.join(HERE, "..", "LaTeX", "figures"))

def save(fig, name, pdf=True):
    """PNG im Simulationsordner; zusaetzlich PDF (Vektor) nach LaTeX/figures/ mit exp-Praefix."""
    fig.savefig(os.path.join(HERE, name + ".png"), dpi=150, bbox_inches="tight")
    if pdf and os.path.isdir(TEX_FIGURES):
        fig.savefig(os.path.join(TEX_FIGURES, f"{EXP}_{name}.pdf"), bbox_inches="tight")

COL_ACC = "#4C72B0"
COL_AOC = "#C44E52"

# ---------------------------------------------------------------------------
# Daten laden und je Seed paaren
# ---------------------------------------------------------------------------
df  = pd.read_csv(CSV)
d   = df[df["step"] == FINAL_STEP]
piv = d.pivot_table(index="seed", columns="algorithm", values=METRIC).dropna()
acc = piv["ACC"].to_numpy()
aoc = piv["AOC"].to_numpy()
n   = len(piv)
diff = aoc - acc                       # gepaarte Differenz je Seed
subtitle = f"{DISPLAY}  |  AOC ⌀={aoc.mean():.3f},  ACC ⌀={acc.mean():.3f},  n={n}"

# ===========================================================================
# 1) SPEARMAN  -- Musterebene
# ===========================================================================
rho, p_rho = stats.spearmanr(acc, aoc)
b, a = np.polyfit(acc, aoc, 1)

fig, ax = plt.subplots(figsize=(6.2, 6.2))
ax.scatter(acc, aoc, s=12, alpha=0.35, edgecolors="none", color=COL_ACC)
ax.plot([0, 1], [0, 1], ls=":", c="grey", lw=1, label="Identitaet")
xs = np.array([acc.min(), acc.max()])
ax.plot(xs, b * xs + a, color=COL_AOC, lw=2, label=f"Regression (Steigung {b:.2f})")
ax.set_xlim(0, 1); ax.set_ylim(0, 1); ax.set_aspect("equal")
ax.set_xlabel("Finaler ARI  ACC  (je Seed)")
ax.set_ylabel("Finaler ARI  AOC  (je Seed)")
sig = "signifikant" if p_rho < ALPHA else "n.s."
ax.set_title(f"Spearman-Rangkorrelation\n$\\rho$ = {rho:.3f}  (p = {p_rho:.2f}, {sig})\n{subtitle}", fontsize=11)
ax.grid(True, alpha=0.25)
ax.legend(loc="upper left", fontsize=9)
fig.tight_layout()
save(fig, "spearman")
plt.close(fig)

# ===========================================================================
# 2) WILCOXON  -- Niveauvergleich (gepaart)
# ===========================================================================
w = stats.wilcoxon(aoc, acc)
nz = diff[diff != 0]
ranks = stats.rankdata(np.abs(nz))
Rplus  = ranks[nz > 0].sum()
Rminus = ranks[nz < 0].sum()
rank_biserial = (Rplus - Rminus) / ranks.sum()      # in [-1, 1]
p_superior  = np.mean(aoc > acc)                     # P(AOC > ACC) je Seed
median_diff = np.median(diff)

fig, ax = plt.subplots(figsize=(7.4, 5.0))
ax.hist(diff, bins=40, color=COL_ACC, alpha=0.85, edgecolor="white", linewidth=0.4)
ax.axvline(0, color="grey", ls=":", lw=1.2)
ax.axvline(median_diff, color=COL_AOC, ls="--", lw=2, label=f"Median = {median_diff:+.3f}")
ax.set_xlabel("Differenz je Seed:  ARI(AOC) − ARI(ACC)")
ax.set_ylabel("Anzahl Seeds")
ptxt = "< 0.001" if w.pvalue < 1e-3 else f"= {w.pvalue:.3f}"
ax.set_title(f"Wilcoxon-Vorzeichen-Rang-Test (gepaart)\n"
             f"p {ptxt}   |   rang-biserial r = {rank_biserial:+.3f}   |   "
             f"P(AOC>ACC) = {p_superior:.2f}\n{subtitle}", fontsize=11)
ax.grid(True, axis="y", alpha=0.25)
ax.legend(loc="upper right", fontsize=9)
fig.tight_layout()
save(fig, "wilcoxon")
plt.close(fig)

# ===========================================================================
# 3) TOST  -- Aequivalenztest auf die gepaarten Differenzen
# ===========================================================================
mean_d = diff.mean()
sd_d   = diff.std(ddof=1)
se_d   = sd_d / np.sqrt(n)
dfree  = n - 1
t_low  = (mean_d - (-DELTA)) / se_d
t_high = (mean_d -  DELTA)  / se_d
p_low  = 1 - stats.t.cdf(t_low, dfree)
p_high = stats.t.cdf(t_high, dfree)
p_tost = max(p_low, p_high)
tcrit  = stats.t.ppf(1 - ALPHA, dfree)
ci_low, ci_high = mean_d - tcrit * se_d, mean_d + tcrit * se_d
equivalent = (ci_low > -DELTA) and (ci_high < DELTA)

fig, ax = plt.subplots(figsize=(7.8, 3.6))
ax.axvspan(-DELTA, DELTA, color="#55A868", alpha=0.15, label=f"Aequivalenzbereich ±{DELTA}")
ax.axvline(-DELTA, color="#55A868", ls="--", lw=1.3)
ax.axvline(DELTA,  color="#55A868", ls="--", lw=1.3)
ax.axvline(0, color="grey", ls=":", lw=1)
ax.errorbar(mean_d, 0, xerr=[[mean_d - ci_low], [ci_high - mean_d]],
            fmt="o", color=COL_AOC, capsize=6, markersize=9, lw=2, label="Mittl. Differenz  (90%-KI)")
lo = min(-DELTA, ci_low) - 0.03
hi = max(DELTA, ci_high) + 0.03
ax.set_xlim(lo, hi); ax.set_yticks([])
ax.set_xlabel("Mittlere Differenz  ARI(AOC) − ARI(ACC)")
verdict = "AEQUIVALENT" if equivalent else "NICHT aequivalent"
ax.set_title(f"TOST-Aequivalenztest  ($\\pm${DELTA})\n"
             f"mittl. Diff = {mean_d:+.3f}  [90%-KI: {ci_low:+.3f}, {ci_high:+.3f}]   "
             f"p$_{{TOST}}$ = {p_tost:.3f}  →  {verdict}\n{subtitle}", fontsize=11)
ax.legend(loc="upper right", fontsize=9)
fig.tight_layout()
save(fig, "tost", pdf=False)  # TOST nur als PNG, nicht in die Arbeit
plt.close(fig)

# ---------------------------------------------------------------------------
print(f"[{DISPLAY}]  n={n}")
print(f"  Spearman  rho = {rho:+.3f}  (p={p_rho:.3f})")
print(f"  Wilcoxon  p {ptxt}  rang-biserial={rank_biserial:+.3f}  P(AOC>ACC)={p_superior:.3f}")
print(f"  TOST(+-{DELTA})  mean_diff={mean_d:+.3f}  90%-KI=[{ci_low:+.3f},{ci_high:+.3f}]  p_TOST={p_tost:.3f}  -> {verdict}")
print("  Grafiken: spearman.png, wilcoxon.png, tost.png")
