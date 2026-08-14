// ═══════════════════════════════════════════════════════════════════════════
//  AntAlgorithm.pde  —  einfacher ACC (mit Zufallslauf, keine short-term memory)
//
//  Pick / Drop Wahrscheinlichkeiten nach Deneubourg (1991) Modell.
//  Arbeitet ausschließlich auf antGrid.
// ═══════════════════════════════════════════════════════════════════════════

static final int NUM_ANTS = 50;

int[]     antX           = new int[NUM_ANTS];
int[]     antY           = new int[NUM_ANTS];
boolean[] antLoaded      = new boolean[NUM_ANTS];
int[]     antCarried     = new int[NUM_ANTS];
long[]    antLoadedSince = new long[NUM_ANTS];  // Schritt, an dem die Ameise aufgenommen hat

// Tracked aktuelle Schritte in Simulation
long antStepCount = 0;

// ─── Tragezeit-Akkumulatoren (werden jedes LOG_INTERVAL zurückgesetzt) ────
long carryDurationAccum = 0;  // Summe der abgeschlossenen Tragezeiten in diesem Intervall
int  carryDurationCount = 0;  // Anzahl abgeschlossener Trage-Ereignisse

// ─── Initialisierung ──────────────────────────────────────────────────────────
void initAnts() {
  for (int i = 0; i < NUM_ANTS; i++) {
    antX[i]           = int(antRandom(GRID_SIZE));
    antY[i]           = int(antRandom(GRID_SIZE));
    antLoaded[i]      = false;
    antCarried[i]     = -1;
    antLoadedSince[i] = 0;
  }
  antStepCount       = 0;
  carryDurationAccum = 0;
  carryDurationCount = 0;
}

// ─── Ein Tick: Alle Ameisen bewegen sich mit Zufallslauf ──────────────────────────────────────────────────
void antStep() {
  for (int i = 0; i < NUM_ANTS; i++) {
    updateAnt(i);
  }
  antStepCount++;
}

void updateAnt(int i) {
  int x = antX[i];
  int y = antY[i];

  if (!antLoaded[i]) {
    // ── Aufnehmen ────────────────────────────────────────────────
    int objId = antGrid[idx(x, y)];
    if (objId != -1) {
      float f        = lookAround(antGrid, objId, x, y);
      float pickProb = pow(K_P / (K_P + f), 2);
      if (antRandom(1.0) < pickProb) {
        antLoaded[i]        = true;
        antCarried[i]       = objId;
        antLoadedSince[i]   = antStepCount;
        antGrid[idx(x, y)]  = -1;
      }
    }
  } else {
    // ── Ablegen ───────────────────────────────────────────────────
    if (antGrid[idx(x, y)] == -1) {
      float f        = lookAround(antGrid, antCarried[i], x, y);
      float dropProb = pow(f / (K_D + f), 2);
      if (antRandom(1.0) < dropProb) {
        carryDurationAccum += antStepCount - antLoadedSince[i];
        carryDurationCount++;
        antGrid[idx(x, y)]  = antCarried[i];
        antCarried[i]       = -1;
        antLoaded[i]        = false;
      }
    }
  }

  antRandomWalk(i);
}

// ─── Zufallslauf ─────────────────────────────────────────────────────
// Zufallslauf in Moore Nachbarschaft auf torodialem Grid
void antRandomWalk(int i) {
  int dx = int(antRandom(3)) - 1;
  int dy = int(antRandom(3)) - 1;
  antX[i] = (antX[i] + dx + GRID_SIZE) % GRID_SIZE;
  antY[i] = (antY[i] + dy + GRID_SIZE) % GRID_SIZE;
}

// ─── Count: Wie viele Ameisen tragen gerade Objekt? ────────────────────
int countLoaded() {
  int n = 0;
  for (int i = 0; i < NUM_ANTS; i++) {
    if (antLoaded[i]) n++;
  }
  return n;
}
