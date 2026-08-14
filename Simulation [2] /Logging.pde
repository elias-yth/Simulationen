// ═══════════════════════════════════════════════════════════════════════════
//  Logging.pde  —  Batch-Modus-Parameter, Metriken, CSV-Export
// ═══════════════════════════════════════════════════════════════════════════

// ─── Batch-Modus-Parameter ────────────────────────────────────────────────
static final boolean BATCH_MODE    = false; // true setzen, um alle Seeds durchzurechnen
static final int     NUM_SEEDS     = 1000;
static final int     MAX_STEPS     = 100000;
static final int     LOG_INTERVAL  = 2000;
static final int     N_SAVE        = 10;   // PNG für die ersten N Seeds im Batch-Modus speichern
static final long    INITIAL_SEED  = 1;  // Seeds: INITIAL_SEED .. INITIAL_SEED+NUM_SEEDS-1

// ─── Batch-Zustand ─────────────────────────────────────────────────────────
int       batchSeedIndex  = 0;
boolean   batchLogged0    = false;
PrintWriter logWriter;

// ─── Intervall-Akkumulatoren ────────────────────────────────────────────────
// Akkumuliert über LOG_INTERVAL Schritte zwischen zwei Snapshots.
// carryAccum: Summe von countLoaded() pro Schritt (ACC-Aktivität)
// movedAccum: Summe von movedCount pro Schritt  (AOC-Mobilität)
// activeAccum: Summe von countActive() pro Schritt (AOC active-agent-steps).
//   Da die Pick-Prüfung eine Aktivierung ablehnen kann, schwankt die Anzahl
//   aktiver Objekte unter NUM_ACTIVE und muss gemessen statt angenommen werden.
// activatedAccum / rejectedAccum: Ausgang der Aktivierungsversuche,
//   genutzt für die Annahmestatistik der Pick-Regel.
long carryAccum     = 0;
long movedAccum     = 0;  // trackt notDroppedCount
long activeAccum    = 0;
long activatedAccum = 0;
long rejectedAccum  = 0;
int  accumSteps     = 0;

void accumulateMetrics() {
  carryAccum     += countLoaded();
  movedAccum     += notDroppedCount;
  activeAccum    += countActive();
  activatedAccum += activatedThisStep;
  rejectedAccum  += activationRejectedThisStep;
  accumSteps++;
}

void resetAccumulators() {
  carryAccum          = 0;
  movedAccum          = 0;
  activeAccum         = 0;
  activatedAccum      = 0;
  rejectedAccum       = 0;
  accumSteps          = 0;
  carryDurationAccum  = 0;
  carryDurationCount  = 0;
  activeDurationAccum = 0;
  activeDurationCount = 0;
}

// ─── Einstellungen der Cluster-Auswertung ─────────────────────────────────
// Zwei Konnektivitätsdefinitionen werden parallel ausgewertet und in
// getrennte Spalten geloggt:
//   von Neumann (N4): nur kantenbenachbarte Zellen        -> CONN_VON_NEUMANN
//   Moore       (N8): kanten- und eckbenachbarte Zellen   -> CONN_MOORE
// Beide verwenden dieselbe Mindestgröße: eine connected component zählt erst
// ab MIN_CLUSTER_SIZE Mitgliedern als Cluster (deklariert in
// AntColonySketch.pde, Wert 4). Kleinere Komponenten gelten als Rauschen,
// bleiben unzugeordnet (-1) und fließen weder in die Clusterzahl noch in
// den ARI ein.
static final boolean CONN_VON_NEUMANN = false;
static final boolean CONN_MOORE       = true;

// ─── CSV-Log öffnen ─────────────────────────────────────────────────────────
void initLogging() {
  logWriter = createWriter("results.csv");
  logWriter.println("algorithm,seed,step,"
                  + "clusters_vn,clusters_moore,"
                  + "mean_similarity,"
                  + "ari_vn,ari_moore,"
                  + "activity,turnover,avg_carry_duration,avg_active_duration,"
                  + "avg_active,activation_reject_rate");
}

// ─── CSV-Log schließen ────────────────────────────────────────────────────────
void closeLogging() {
  if (logWriter != null) {
    logWriter.flush();
    logWriter.close();
    logWriter = null;
    println("Logging complete - results.csv saved.");
  }
}

// ─── Eine Snapshot-Zeile für beide Algorithmen schreiben ──────────────────
void logSnapshot(long seed, long step) {
  // Mittlere Aktivität über das vorangegangene Intervall (bzw. 1 für den Schritt-0-Snapshot)
  float avgCarry = accumSteps > 0 ? (float) carryAccum / accumSteps : countLoaded();
  float avgMoved = accumSteps > 0 ? (float) movedAccum / accumSteps : notDroppedCount;
  // Turnover, normiert pro transportierendem Agenten:
  // ACC: Drops pro tragender Ameise pro Schritt          (carryAccum  = carrying-ant-steps)
  // AOC: Deaktivierungen pro aktivem Objekt pro Schritt  (activeAccum = active-object-steps)
  // activeAccum ersetzt die frühere Konstante NUM_ACTIVE, weil die Pick-Prüfung
  // bei der Aktivierung die Anzahl aktiver Objekte schwanken lässt.
  float avgTurnover = activeAccum > 0
      ? (float) activeDurationCount / (float) activeAccum : 0;
  float antTurnover = carryAccum > 0
      ? (float) carryDurationCount / (float) carryAccum : 0;

  // Mittlere Anzahl gleichzeitig aktiver Objekte (AOC)
  float avgActive = accumSteps > 0 ? (float) activeAccum / accumSteps : countActive();

  // Anteil der von der Pick-Prüfung abgelehnten Aktivierungsversuche (AOC)
  long  attempts   = activatedAccum + rejectedAccum;
  float rejectRate = attempts > 0 ? (float) rejectedAccum / attempts : 0;

  // Mittlere Tragezeit für ACC in diesem Intervall (-1, falls keine Drops stattfanden)
  float avgCarryDuration = carryDurationCount > 0
      ? (float) carryDurationAccum / carryDurationCount : -1;

  // Mittlere Aktivzeit für AOC in diesem Intervall (-1, falls keine Deaktivierungen stattfanden)
  float avgActiveDuration = activeDurationCount > 0
      ? (float) activeDurationAccum / activeDurationCount : -1;

  // Spalten: algorithm,seed,step,clusters_vn,clusters_moore,mean_similarity,
  //          ari_vn,ari_moore,activity,turnover,
  //          avg_carry_duration,avg_active_duration
  // clusters_vn / ari_vn    : von-Neumann-Konnektivität (N4), min. 4 Objekte
  // clusters_moore/ari_moore: Moore-Konnektivität (N8),       min. 4 Objekte
  // mean_similarity ist unabhängig von der Clusterdefinition und bleibt einfach.
  // turnover: abgeschlossene Transporte pro transportierendem Agenten pro Schritt.
  // ACC: Drops / carrying-ant-steps.  AOC: Deaktivierungen / (Schritte * NUM_ACTIVE).
  // Entspricht dem Kehrwert der mittleren Transportdauer des Intervalls.
  // ACC nutzt avg_carry_duration; avg_active_duration bleibt leer.
  // AOC nutzt avg_active_duration; avg_carry_duration bleibt leer.
  // avg_active: mittlere Anzahl aktiver Objekte pro Schritt (nur AOC).
  // activation_reject_rate: Anteil der von der Pick-Prüfung
  // pickProb = (K_P/(K_P+f))^2 abgelehnten Aktivierungsversuche (nur AOC).
  // Beide Spalten bleiben für ACC leer.

  // ── ACC: beide Konnektivitätsdefinitionen, unabhängig ausgewertet ───────
  int[]  antAssignVN = assignClusters(antGrid, null, CONN_VON_NEUMANN, MIN_CLUSTER_SIZE);
  int[]  antAssignMO = assignClusters(antGrid, null, CONN_MOORE,       MIN_CLUSTER_SIZE);
  int    antClustVN  = countAssignedClusters(antAssignVN);
  int    antClustMO  = countAssignedClusters(antAssignMO);
  float  antARIVN    = computeARI(antAssignVN);
  float  antARIMO    = computeARI(antAssignMO);
  float  antSim      = computeMeanSimilarity(antGrid, null);
  String antCarryDur = carryDurationCount > 0
      ? nf((float) carryDurationAccum / carryDurationCount, 1, 2) : "";
  logWriter.println("ACC," + seed + "," + step + ","
                    + antClustVN + "," + antClustMO + ","
                    + nf(antSim,1,4) + ","
                    + nf(antARIVN,1,4) + "," + nf(antARIMO,1,4) + ","
                    + nf(avgCarry,1,4) + "," + nf(antTurnover,1,4) + ","
                    + antCarryDur + ",,,");

  // ── AOC: beide Konnektivitätsdefinitionen, unabhängig ausgewertet ───────
  int[]  objAssignVN = assignClusters(objGrid, isActive, CONN_VON_NEUMANN, MIN_CLUSTER_SIZE);
  int[]  objAssignMO = assignClusters(objGrid, isActive, CONN_MOORE,       MIN_CLUSTER_SIZE);
  int    objClustVN  = countAssignedClusters(objAssignVN);
  int    objClustMO  = countAssignedClusters(objAssignMO);
  float  objARIVN    = computeARI(objAssignVN);
  float  objARIMO    = computeARI(objAssignMO);
  float  objSim      = computeMeanSimilarity(objGrid, isActive);
  String objActiveDur = activeDurationCount > 0
      ? nf((float) activeDurationAccum / activeDurationCount, 1, 2) : "";
  logWriter.println("AOC," + seed + "," + step + ","
                    + objClustVN + "," + objClustMO + ","
                    + nf(objSim,1,4) + ","
                    + nf(objARIVN,1,4) + "," + nf(objARIMO,1,4) + ","
                    + nf(avgMoved,1,4) + "," + nf(avgTurnover,1,4)
                    + ",," + objActiveDur + ","
                    + nf(avgActive,1,4) + "," + nf(rejectRate,1,4));

  resetAccumulators();
  logWriter.flush();
}

// ─── Räumliche Cluster-IDs per BFS zuweisen (nur passive Objekte) ────────
// Connected-Component-Labelling auf dem toroidalen Belegungsgrid.
//
//   moore == false -> von-Neumann-Nachbarschaft (N4): die vier kantenbenachbarten
//                     Zellen. Diagonaler Kontakt verbindet NICHT.
//   moore == true  -> Moore-Nachbarschaft (N8): die acht umliegenden Zellen,
//                     diagonaler Kontakt verbindet.
//
// Eine Komponente wird nur als Cluster akzeptiert, wenn sie mindestens minSize
// Objekte enthält. Mitglieder kleinerer Komponenten bleiben bei -1 (Rauschen)
// und sind damit von countAssignedClusters() und computeARI() ausgeschlossen.
//
// Rückgabe: int[NUM_OBJECTS] mit Cluster-ID (0-basiert) oder -1 bei Rauschen/nicht ausgewertet.
int[] assignClusters(int[] grid, boolean[] activeFlags, boolean moore, int minSize) {
  int[] assignment = new int[NUM_OBJECTS];
  for (int i = 0; i < NUM_OBJECTS; i++) assignment[i] = -1;

  boolean[] visited = new boolean[GRID_SIZE * GRID_SIZE];
  int[] qx      = new int[NUM_OBJECTS];
  int[] qy      = new int[NUM_OBJECTS];
  int[] members = new int[NUM_OBJECTS];
  int   clusterId = 0;

  for (int x = 0; x < GRID_SIZE; x++) {
    for (int y = 0; y < GRID_SIZE; y++) {
      int id = grid[idx(x, y)];
      if (id == -1) continue;
      if (activeFlags != null && activeFlags[id]) continue;
      if (visited[idx(x, y)]) continue;

      int head = 0, tail = 0, memberCount = 0;
      qx[tail] = x; qy[tail] = y; tail++;
      visited[idx(x, y)] = true;

      while (head < tail) {
        int cx = qx[head], cy = qy[head]; head++;
        int cid = grid[idx(cx, cy)];
        if (cid != -1 && (activeFlags == null || !activeFlags[cid]))
          members[memberCount++] = cid;

        for (int dx = -1; dx <= 1; dx++) {
          for (int dy = -1; dy <= 1; dy++) {
            if (dx == 0 && dy == 0) continue;
            // von Neumann: die vier diagonalen Offsets überspringen
            if (!moore && dx != 0 && dy != 0) continue;
            int nx  = (cx + dx + GRID_SIZE) % GRID_SIZE;
            int ny  = (cy + dy + GRID_SIZE) % GRID_SIZE;
            int nid = grid[idx(nx, ny)];
            if (nid == -1) continue;
            if (activeFlags != null && activeFlags[nid]) continue;
            if (visited[idx(nx, ny)]) continue;
            visited[idx(nx, ny)] = true;
            qx[tail] = nx; qy[tail] = ny; tail++;
          }
        }
      }

      // Komponente nur akzeptieren, wenn sie die Mindestgröße erreicht.
      if (memberCount >= minSize) {
        for (int m = 0; m < memberCount; m++) assignment[members[m]] = clusterId;
        clusterId++;
      }
    }
  }
  return assignment;
}

// ─── Anzahl unterschiedlicher Cluster-IDs zählen ─────────────────────────
int countAssignedClusters(int[] assignment) {
  boolean[] seen = new boolean[NUM_OBJECTS];
  int count = 0;
  for (int i = 0; i < NUM_OBJECTS; i++) {
    if (assignment[i] >= 0 && !seen[assignment[i]]) {
      seen[assignment[i]] = true;
      count++;
    }
  }
  return count;
}

// ─── Mittlere Nachbarschaftsähnlichkeit über passive Objekte ─────────────
float computeMeanSimilarity(int[] grid, boolean[] activeFlags) {
  float sum   = 0.0;
  int   count = 0;
  for (int x = 0; x < GRID_SIZE; x++) {
    for (int y = 0; y < GRID_SIZE; y++) {
      int id = grid[idx(x, y)];
      if (id == -1) continue;
      if (activeFlags != null && activeFlags[id]) continue;
      sum += lookAround(grid, id, x, y, activeFlags);
      count++;
    }
  }
  return count > 0 ? sum / count : 0.0;
}

// ─── Adjusted Rand Index (Hubert & Arabie, 1985) ─────────────────────────
float computeARI(int[] assignment) {
  int n = 0;
  for (int i = 0; i < NUM_OBJECTS; i++) if (assignment[i] >= 0) n++;
  if (n < 2) return 0.0;

  int[] ids = new int[n];
  int k = 0;
  for (int i = 0; i < NUM_OBJECTS; i++) if (assignment[i] >= 0) ids[k++] = i;

  long tp = 0, fp = 0, fn = 0;
  for (int i = 0; i < n; i++) {
    for (int j = i + 1; j < n; j++) {
      int a = ids[i], b = ids[j];
      boolean samePred = assignment[a] == assignment[b];
      boolean sameTrue = objLabel[a]   == objLabel[b];
      if      (samePred &&  sameTrue) tp++;
      else if (samePred && !sameTrue) fp++;
      else if (!samePred && sameTrue) fn++;
    }
  }

  long   total    = (long) n * (n - 1) / 2;
  if (total == 0) return 1.0;

  double expected = (double)(tp + fp) * (tp + fn) / total;
  double numer    = tp - expected;
  double denom    = 0.5 * ((tp + fp) + (tp + fn)) - expected;
  if (denom == 0.0) return 1.0;
  return (float)(numer / denom);
}
