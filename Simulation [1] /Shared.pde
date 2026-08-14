// ═══════════════════════════════════════════════════════════════════════════
//  Shared.pde  —  Grid, 2D Objektdaten, Gaussian-Generierung, lookAround
// ═══════════════════════════════════════════════════════════════════════════

// ─── Shared parameters ────────────────────────────────────────────────────
static final long  SEED             = 1;
static final int   GRID_SIZE        = 40;
static final int   NUM_OBJECTS      = 200;  // Objekte insgesamt (alle Cluster zusammen)
static final int   PERCEPTION_RADIUS = 1;

static final int   NUM_ACTIVE        = 50;   // aktive Objekte (Rest ist passiv)

// ALPHA: Skalierungsfaktor für die similarity.
// In 2D der Abstand im feature space, bei dem similarity = 0 ist.
// Objekte näher als ALPHA gelten als ähnlich, weiter entfernt als unähnlich.
// Relativ zur Streuung der Gaussian-Cluster wählen.
static final float ALPHA             = 0.5;

static final float K_P               = 0.15;  // Pick Wahrscheinlichkeit (nur für ACC)
static final float K_D               = 0.3;   // Drop Wahrscheinlichkeit

// ─── Gaussian cluster Definition ─────────────────────────────────────────
static final int   NUM_CLUSTERS      = 4;
static final float CLUSTER_STD       = 0.08;  // Streuung von einem Gaussian Cluster
static final float[] CLUSTER_CX = { 0.2, 0.8, 0.2, 0.8 };
static final float[] CLUSTER_CY = { 0.2, 0.2, 0.8, 0.8 };

// ─── Objekte ──────────────────────────────────────────────────────────
float[] objX     = new float[NUM_OBJECTS];  // feature-space x  in [0,1]
float[] objY     = new float[NUM_OBJECTS];  // feature-space y  in [0,1]
int[]   objLabel = new int[NUM_OBJECTS];    // ground-truth Cluster-Index (0..NUM_CLUSTERS-1)

// ─── Grids je Algorithmus ──────────────────────────────────────────────────
int[] antGrid = new int[GRID_SIZE * GRID_SIZE];  // -1 = leere Zelle, sonst objectID
int[] objGrid = new int[GRID_SIZE * GRID_SIZE];

// ─── Zufallsströme je Algorithmus ─────────────────────────────────────────
// ACC und AOC ziehen jeweils aus einem EIGENEN Generator, beide mit demselben
// currentSeed in resetAll() initialisiert. Gleiche Startsequenz, aber
// vollständig entkoppelt: die Anzahl der Aufrufe des einen Algorithmus
// verschiebt nicht mehr den Strom des anderen. Das globale random()/
// randomSeed() bleibt für die gemeinsame Objekterzeugung und Grid-Platzierung
// unten reserviert, damit beide Algorithmen denselben Datensatz sehen.
java.util.Random antRng;   // ACC (AntAlgorithm.pde)
java.util.Random objRng;   // AOC (ObjectAlgorithm.pde)

// Gleichverteilter float in [0, high), aus dem jeweiligen Strom gezogen.
// Entspricht Processings random(high), liest aber aus antRng / objRng statt
// aus dem globalen Generator.
float antRandom(float high) { return (float)(antRng.nextDouble() * high); }
float objRandom(float high) { return (float)(objRng.nextDouble() * high); }

// ─── Hilfsfunktion ───────────────────────────────────────────────────────────────
int idx(int x, int y) {
  return x * GRID_SIZE + y;
}

// ─── Euklidischer Abstand in feature space ─────────────────────────────────
float featureDist(int idA, int idB) {
  float dx = objX[idA] - objX[idB];
  float dy = objY[idA] - objY[idB];
  return sqrt(dx * dx + dy * dy);
}

// ─── Initialisierung ───────────────────────────────────────────────────────────
void initShared() {
  generateGaussianObjects();
  placeObjectsOnGrids();
}

// NUM_OBJECTS Datenpunkte aus NUM_CLUSTERS Gaussian-Verteilungen erzeugen.
// Punkte werden auf [0,1] geclamped, damit keine outlier den feature space verlassen.
void generateGaussianObjects() {
  int perCluster = NUM_OBJECTS / NUM_CLUSTERS;

  for (int c = 0; c < NUM_CLUSTERS; c++) {
    for (int j = 0; j < perCluster; j++) {
      int id = c * perCluster + j;
      objLabel[id] = c;

      // Box-Muller Sample um das Cluster-Zentrum
      float u1 = random(1.0);
      float u2 = random(1.0);
      float gauss1 = sqrt(-2.0 * log(u1 + 0.0001)) * cos(TWO_PI * u2);
      float gauss2 = sqrt(-2.0 * log(u1 + 0.0001)) * sin(TWO_PI * u2);

      objX[id] = constrain(CLUSTER_CX[c] + gauss1 * CLUSTER_STD, 0.0, 1.0);
      objY[id] = constrain(CLUSTER_CY[c] + gauss2 * CLUSTER_STD, 0.0, 1.0);
    }
  }
}

// Alle Objekte an identische zufällige Grid-Positionen in beide Grids setzen
void placeObjectsOnGrids() {
  for (int i = 0; i < GRID_SIZE * GRID_SIZE; i++) {
    antGrid[i] = -1;
    objGrid[i] = -1;
  }

  int placed = 0;
  while (placed < NUM_OBJECTS) {
    int x = int(random(GRID_SIZE));
    int y = int(random(GRID_SIZE));
    if (antGrid[idx(x, y)] == -1) {
      antGrid[idx(x, y)] = placed;
      objGrid[idx(x, y)] = placed;
      placed++;
    }
  }
}

// ─── Ähnlichkeitsfunktion f(o) ────────────────────────────────
// Euklidischer Abstand im 2D feature space.
// similarity(a, b) = max(0, 1 - dist(a,b) / ALPHA)
// f = mittlere similarity über alle Zellen im perception window
// Variante ohne Filter — genutzt vom Ant-Algorithmus, dessen getragene
// Objekte bereits aus antGrid entfernt sind und daher nicht wahrgenommen
// werden können.
float lookAround(int[] grid, int targetId, int cx, int cy) {
  return lookAround(grid, targetId, cx, cy, null);
}

// skipFlags[objectId] == true  ->  Objekt gilt als nicht vorhanden.
// Die Zelle zählt trotzdem zu totalCells und trägt damit wie eine leere
// Zelle mit 0 bei. Das entspricht dem Ant-Algorithmus, bei dem ein
// getragenes Objekt eine echt leere Zelle hinterlässt, die ebenfalls im
// Nenner bleibt.
float lookAround(int[] grid, int targetId, int cx, int cy, boolean[] skipFlags) {
  if (targetId == -1) return 0.0;

  float simSum     = 0.0;
  int   totalCells = 0;

  for (int dx = -PERCEPTION_RADIUS; dx <= PERCEPTION_RADIUS; dx++) {
    for (int dy = -PERCEPTION_RADIUS; dy <= PERCEPTION_RADIUS; dy++) {
      if (dx == 0 && dy == 0) continue;

      int nx = (cx + dx + GRID_SIZE) % GRID_SIZE;
      int ny = (cy + dy + GRID_SIZE) % GRID_SIZE;
      totalCells++;

      int nId = grid[idx(nx, ny)];
      if (nId != -1) {
        if (skipFlags != null && skipFlags[nId]) continue;
        float dist = featureDist(targetId, nId);
        simSum += max(0.0, 1.0 - (dist / ALPHA));
      }
    }
  }

  return totalCells > 0 ? simSum / totalCells : 0.0;
}
