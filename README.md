# Simulation: Ant Colony Clustering vs. Active Object Clustering

Processing-Sketches zum Vergleich zweier Clustering-Algorithmen: Ant Colony Clustering (ACC) nach Deneubourg (1991) und der ameisenlose Active Object Clustering (AOC). Der Ordner enthält zwei Varianten des AOC-Aktivierungsmechanismus:

- **`Simulation [1]`**: AOC-Grundvariante — nach einer Deaktivierung wird sofort und unbedingt ein zufälliges passives Objekt aktiviert.
- **`Simulation [2]`**: AOC mit Pick — die Aktivierung muss zusätzlich eine Wahrscheinlichkeitsprüfung bestehen, analog zur ACC-Pick-Formel; abgelehnte Versuche lassen den Slot leer.

Beide Varianten arbeiten auf demselben Gitter (`antGrid`/`objGrid`, Moore-Nachbarschaft) mit identischen `NUM_OBJECTS = 200` Objekten aus `NUM_CLUSTERS = 4` Gauß-Clustern und implementieren beide Algorithmen (ACC, AOC) parallel im selben Sketch, sodass sie direkt vergleichbar sind. Der Unterschied liegt ausschließlich in der AOC-Aktivierungsregel.

---

## Ordnerstruktur

Beide Ordner enthalten dieselben Kern-Dateien:

| Datei                                                                                                       | Inhalt                                                                         |
| ----------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| `Shared.pde`                                                                                                | Parameter, Objektgenerierung, Zufallsströme, Ähnlichkeitsfunktion `lookAround` |
| `AntAlgorithm.pde`                                                                                          | ACC-Algorithmus (identisch in beiden Ordnern)                                  |
| `ObjectAlgorithm.pde`                                                                                       | AOC-Algorithmus (unterscheidet sich zwischen den Ordnern, siehe unten)         |
| `AntColonySketch.pde`                                                                                       | Processing-Hauptsketch (Visualisierung, Steuerung, Batch-Modus)                |
| `Logging.pde`                                                                                               | Batch-Modus, Metrikberechnung, CSV-Export                                      |
| `generate_plots.py`, `plot_carry_duration.py`, `plot_seeds.py`, `plot_turnover.py`, `statistische_tests.py` | Auswertung von `results.csv`                                                   |

Ein Batch-Lauf erzeugt zusätzlich `results.csv` sowie PNGs in `frames/` und `figures/`.

---

## Gemeinsames Setup (`Shared.pde`)

**Daten:** Jedes Objekt besitzt 2D-Feature-Koordinaten (`objX`, `objY`) aus einer Gauß-Verteilung um eines von vier Clusterzentren sowie eine Grid-Position, identisch für ACC und AOC (siehe `placeObjectsOnGrids`).

**Zufallsströme:** ACC und AOC ziehen aus getrennten `java.util.Random`-Instanzen (`antRng`, `objRng`), beide mit demselben `currentSeed` initialisiert. Das globale `random()` bleibt für Objekterzeugung und Grid-Platzierung reserviert, damit beide Algorithmen denselben Datensatz sehen, ohne dass die Anzahl der Zufallsaufrufe vom einen Algorithmus den Strom des anderen verschiebt.

**Ähnlichkeitsfunktion `lookAround`:** Berechnet die Nachbarschaftsähnlichkeit `f(o)` eines Objekts als mittlere Ähnlichkeit `max(0, 1 - dist/α)` über die Moore-Nachbarschaft (`PERCEPTION_RADIUS = 1`). Die `skipFlags`-Variante blendet aktive Objekte aus der Wahrnehmung aus, genutzt von AOC, damit ein aktives Objekt andere aktive Objekte nicht als Nachbarn zählt. (Sehr wichtig, da sonst der Algorithmus nicht wie gewünscht funktioniert)

**Gemeinsame Parameter:**

| Parameter           | Wert       | Bedeutung                                |
| ------------------- | ---------- | ---------------------------------------- |
| `GRID_SIZE`         | 40         | 40 x 40 Grid                             |
| `NUM_OBJECTS`       | 200        | Gesamtzahl der Objekte                   |
| `NUM_CLUSTERS`      | 4          | Anzahl der Gauß-Cluster                  |
| `PERCEPTION_RADIUS` | 1          | Wahrnehmungsradius (Moore-Nachbarschaft) |
| `ALPHA`             | 0.5        | Schwellenwert für Feature-Ähnlichkeit    |
| `NUM_ACTIVE`        | 50         | Aktive Objekte im AOC-Algorithmus        |
| `NUM_ANTS`          | 50         | Ameisen im ACC-Algorithmus               |
| `K_P` / `K_D`       | 0.15 / 0.3 | Pick- bzw. Drop-Schwelle                 |

---

## ANT (`AntAlgorithm.pde`)

Klassischer Ant Colony Clustering (ACC) nach Deneubourg (1991), identisch in beiden Ordnern. `NUM_ANTS = 50` Agenten bewegen sich unabhängig per Zufallslauf durch das Grid. Pro Tick versucht jede Ameise, ein Objekt aufzunehmen oder abzulegen:

- **Pick:** Findet ein Objekt in ihrer Zelle. Je geringer die Nachbarschaftsähnlichkeit `f`, desto höher die Aufnahmewahrscheinlichkeit: `p_pick = (K_P / (K_P + f))²`.
- **Drop:** Trägt die Ameise ein Objekt, legt sie es an ihrer aktuellen Zelle ab, sofern diese frei ist. Je höher `f`, desto höher die Ablegewahrscheinlichkeit: `p_drop = (f / (K_D + f))²`.
- Nach der Pick-/Drop-Entscheidung macht jede Ameise einen Zufallslauf-Schritt in der Moore-Nachbarschaft.

Die mittlere Tragezeit wird pro abgeschlossenem Transport erfasst (`carryDurationAccum`) und alle `LOG_INTERVAL` Schritte in `results.csv` geschrieben.

---

## OBJECT (`ObjectAlgorithm.pde`) — der Unterschied zwischen den beiden Ordnern

Self-Organising Object (AOC) Algorithmus, ameisenlos. `NUM_ACTIVE = 50` Objekte sind aktiv und bewegen sich selbst, die übrigen sind passiv. In beiden Ordnern gilt:

- **Drop-Entscheidung (zuerst):** `f` wird an der aktuellen Zelle berechnet; bei hohem `f` wird das Objekt passiv, `p_drop = (f / (K_D + f))²`.
- **Zufallslauf:** Zellexklusivität ist gelockert — ein aktives Objekt darf über ein passives Objekt drüberlaufen (das passive Objekt behält seine Zelle), sich dort aber nicht niederlassen. Steht ein Objekt auf einem passiven, wird die Drop-Prüfung für diesen Tick nicht durchgeführt.

Danach unterscheiden sich die beiden Ordner in der Aktivierung des Nachfolgers:

|                        | `Simulation [1]` — AOC Grundvariante                                                                                                                                                       | `Simulation [2]` — AOC mit Pick                                                                                                                                                                                                                                                                                                                 |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Nachfolger aktivieren  | Es wird immer ein zufälliges passives Objekt (gleichverteilt aus allen Kandidaten ohne aktives Objekt darüber) wird direkt in den frei gewordenen Slot aktiviert (`deactivateAndReplace`). | Der Slot bleibt zunächst leer. Am Ende jedes Ticks macht jeder leere Slot genau einen Aktivierungsversuch: ein passiver Kandidat wird gleichverteilt gezogen und muss die ACC-Pick-Formel `(K_P/(K_P+f))²` bestehen (`refillEmptySlots` / `tryActivateIntoSlot`). Bei Ablehnung bleibt der Slot leer und wird im nächsten Tick erneut versucht. |
| Anzahl aktiver Objekte | Immer genau `NUM_ACTIVE`.                                                                                                                                                                  | Schwankt unter `NUM_ACTIVE`, abhängig ob Pickprüfung besteht wird oder nicht.                                                                                                                                                                                                                                                                   |
| Zusätzliche Metrik     | —                                                                                                                                                                                          | `activationRejectedThisStep`, geloggt als `avg_active` / `activation_reject_rate` in `results.csv`, ausgewertet in `plot_activation.py`.                                                                                                                                                                                                        |

---

## Batch-Modus und Auswertung (`Logging.pde`, Python-Skripte)

Mit `BATCH_MODE = true` (in `Logging.pde`) läuft der Sketch über `NUM_SEEDS` Seeds à `MAX_STEPS` Schritte und schreibt alle `LOG_INTERVAL` Schritte eine Zeile pro Algorithmus in `results.csv`:

`algorithm, seed, step, clusters_vn, clusters_moore, mean_similarity, ari_vn, ari_moore, activity, turnover, avg_carry_duration, avg_active_duration` — in `Simulation [2]` zusätzlich `avg_active, activation_reject_rate`.

Clusterzahl und Adjusted Rand Index (ARI, Hubert & Arabie 1985) werden für zwei Konnektivitätsdefinitionen parallel berechnet: von Neumann (N4, nur kantenbenachbarte Zellen) und Moore (N8, zusätzlich diagonal). Eine connected component zählt ab `MIN_CLUSTER_SIZE = 4` Mitgliedern als Cluster, kleinere Komponenten gelten als Rauschen und bleiben unzugeordnet.

Die Python-Skripte lesen `results.csv` und legen ihre Grafiken in `figures/` ab:

| Skript                   | Grafik                                                                         |
| ------------------------ | ------------------------------------------------------------------------------ |
| `generate_plots.py`      | ARI-Konvergenz (von Neumann / Moore / Vergleich)                               |
| `plot_carry_duration.py` | Mittlere Trage- bzw. Aktivzeit über den Verlauf                                |
| `plot_seeds.py`          | Clusteranzahl-Verlauf ausgewählter Seeds ± Std-Band                            |
| `plot_turnover.py`       | Turnover ACC vs. AOC                                                           |
| `statistische_tests.py`  | Seed-weiser ACC-vs-AOC-Vergleich bei Schritt 100.000: Spearman, Wilcoxon, TOST |
| `plot_activation.py`     | Aktive Objektzahl und Ablehnungsrate der Pick-Prüfung                          |

`statistische_tests.py` exportiert PDFs zusätzlich nach `../LaTeX/figures/` mit Präfix `exp1`/`exp2` — setzt eine LaTeX-Ordnerstruktur neben diesem Repo voraus und ist ohne sie nicht lauffähig, bricht dann aber nur den PDF-Export ab (die PNGs im Sim-Ordner werden trotzdem geschrieben).

---

## Steuerung (interaktiver Modus, `BATCH_MODE = false`)

`SPACE` Pause · `N` Schritt · `R` Reset · `S` neuer Seed · `1`/`2`/`B` Ansicht (Ant-Vollbild / Obj-Vollbild / beide nebeneinander) · `+`/`-` Tempo · `T` Tempo eingeben · `A` Agenten ein-/ausblenden · `P` manueller Screenshot
