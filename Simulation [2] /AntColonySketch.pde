// ═══════════════════════════════════════════════════════════════════════════
//  AntColonySketch.pde  —  Split-Screen-Vergleich (2D-Gauß-Daten)
//
//  Farbe = ground truth Cluster-Label, damit man auf einen Blick sieht, ob
//  der Algorithmus die vier Gaussian Gruppen korrekt sortiert
//
//  Modi:      B = beide nebeneinander   1 = Ant Vollbild   2 = Obj Vollbild
//  STEUERUNG: SPACE Pause  N Schritt  R Reset  S neuer Seed  1/2/B Ansicht  +/- Tempo  T Eingabe
// ═══════════════════════════════════════════════════════════════════════════

// ─── Display-Konstanten ────────────────────────────────────────────────────
static final int CELL_SIZE = 10;
static final int HUD_H     = 95;
static final int DATA_H    = 245;   // Statistikleiste unterhalb der Sim-Panels
                                    // (4 Zeilen: N4/N8 x clusters/noise)
static final int PADDING   = 6;

static final float NOISE_THRESH = 0.15;  // sim < dieser Wert = noise (nur passive Objekte)

static final int ANT_R    = 3;
static final int ACTIVE_R = 5;

// ─── Cluster-Farben (ein hue pro Cluster, gleichmäßig auf dem HSB-Kreis) ─
// Wird zur Laufzeit in setup() gesetzt, sobald NUM_CLUSTERS bekannt ist.
float[] clusterHue;

// ─── Tempo ────────────────────────────────────────────────────────────────
int stepsPerFrame = 5;
static final int MIN_SPF = 1;
static final int MAX_SPF = 500;

// ─── Zustand ────────────────────────────────────────────────────────────────
boolean paused      = true;
boolean showAgents  = false;
boolean pendingScreenshot     = false;
String  pendingScreenshotName = "";
boolean step0ScreenshotDone   = false;

// ─── Carrying-/Active-Verlauf ────────────────────────────────────────────
static final int CARRY_HISTORY_LEN = 300;
static final int[] SCREENSHOT_STEPS = {0, 5000, 10000, 50000, 100000};  // Schritte, bei denen automatisch gespeichert wird
int[] carryHistory   = new int[CARRY_HISTORY_LEN];
int   carryHistoryPtr = 0;
float[] activeHistory  = new float[CARRY_HISTORY_LEN];  // mittlere Deaktivierungen/Schritt pro Frame
int     activeHistoryPtr = 0;

// ─── Cluster-Statistik ────────────────────────────────────────────────────
// Aktualisierungstakt fuer Clusterzaehler und ARI im HUD.
// Auf LOG_INTERVAL gesetzt, damit die Anzeige demselben Raster folgt
// wie der CSV-Export im Batchmodus.
int  CLUSTER_CHECK_INTERVAL = 2000;
long lastClusterCalcStep    = -1;
// Je Konnektivitaetsdefinition ein eigener Satz Zaehler.
// VN = von Neumann (N4), MO = Moore (N8). Beide mit MIN_CLUSTER_SIZE = 4,
// identisch zur CSV-Auswertung in Logging.pde.
int[] antClusterCountsVN = new int[0];
int[] antNoiseCountsVN   = new int[0];
int[] antClusterCountsMO = new int[0];
int[] antNoiseCountsMO   = new int[0];
int[] objClusterCountsVN = new int[0];
int[] objNoiseCountsVN   = new int[0];
int[] objClusterCountsMO = new int[0];
int[] objNoiseCountsMO   = new int[0];
// Aktueller ARI gegen die Ground-Truth-Labels, je Konnektivitaet.
// Wird zusammen mit den Clusterzaehlern aktualisiert (alle
// CLUSTER_CHECK_INTERVAL Schritte), nicht bei jedem Tick.
float antARIVN = 0, antARIMO = 0;
float objARIVN = 0, objARIMO = 0;

int antTotalClustersVN = 0, antTotalNoiseVN = 0;
int antTotalClustersMO = 0, antTotalNoiseMO = 0;
int objTotalClustersVN = 0, objTotalNoiseVN = 0;
int objTotalClustersMO = 0, objTotalNoiseMO = 0;
char    viewMode    = 'B';
long    currentSeed = SEED;  // aktiver Seed, S erhöht ihn, R verwendet ihn erneut

boolean typing     = false;
String  typedInput = "";

int panelW, panelH;

// ─── Setup ────────────────────────────────────────────────────────────────
void setup() {
  panelW = GRID_SIZE * CELL_SIZE;
  panelH = GRID_SIZE * CELL_SIZE;

  size(820, 740);
  colorMode(HSB, 1.0, 1.0, 1.0, 1.0);
  textFont(createFont("Monospaced", 12));

  // Jedem Cluster einen gleichmäßig verteilten hue zuweisen
  clusterHue = new float[NUM_CLUSTERS];
  for (int c = 0; c < NUM_CLUSTERS; c++) {
    clusterHue[c] = (float) c / NUM_CLUSTERS;
  }

  resetAll();
  if (BATCH_MODE) {
    initLogging();
    stepsPerFrame = LOG_INTERVAL;
    paused = false;
    println("Batch mode started: " + NUM_SEEDS + " seeds x " + MAX_STEPS + " steps.");
  }
}

void resetAll() {
  randomSeed(currentSeed);   // gemeinsamer Strom: Objekterzeugung + Platzierung
  initShared();
  // Unabhängige Ströme je Algorithmus, identisch geseedet (siehe Shared.pde).
  antRng = new java.util.Random(currentSeed);
  objRng = new java.util.Random(currentSeed);
  initAnts();
  initObjectAlgorithm();
  paused = true;
  batchLogged0 = false;
  carryHistory    = new int[CARRY_HISTORY_LEN];
  carryHistoryPtr = 0;
  activeHistory   = new float[CARRY_HISTORY_LEN];
  activeHistoryPtr = 0;
  antARIVN = 0; antARIMO = 0;
  objARIVN = 0; objARIMO = 0;
  antClusterCountsVN = new int[NUM_CLUSTERS];
  antNoiseCountsVN   = new int[NUM_CLUSTERS];
  antClusterCountsMO = new int[NUM_CLUSTERS];
  antNoiseCountsMO   = new int[NUM_CLUSTERS];
  objClusterCountsVN = new int[NUM_CLUSTERS];
  objNoiseCountsVN   = new int[NUM_CLUSTERS];
  objClusterCountsMO = new int[NUM_CLUSTERS];
  objNoiseCountsMO   = new int[NUM_CLUSTERS];
  antTotalClustersVN = 0; antTotalNoiseVN = 0;
  antTotalClustersMO = 0; antTotalNoiseMO = 0;
  objTotalClustersVN = 0; objTotalNoiseVN = 0;
  objTotalClustersMO = 0; objTotalNoiseMO = 0;
  lastClusterCalcStep = -1;
}


// ─── Screenshot im Batch-Modus (beide Panels + Statistikleiste) ───────────
void saveBatchScreenshot() {
  showAgents = false;
  background(0.0, 0.0, 0.1);
  pushMatrix(); translate(0, HUD_H); drawGridPanel(antGrid, false); popMatrix();
  stroke(0.0, 0.0, 0.3); strokeWeight(1);
  line(panelW + PADDING/2, HUD_H, panelW + PADDING/2, HUD_H + panelH);
  pushMatrix(); translate(panelW + PADDING, HUD_H); drawGridPanel(objGrid, true); popMatrix();
  drawHUD(); drawStatsStrip();
  save("frames/screenshot_seed" + currentSeed + "_step" + antStepCount + ".png");
  println("Screenshot: seed " + currentSeed + " step " + antStepCount);
}

// ─── Draw-Loop ────────────────────────────────────────────────────────────
void draw() {
  background(0.0, 0.0, 0.1);

  // ── Batch-Modus ─────────────────────────────────────────────────────────
  if (BATCH_MODE) {
    // Schritt 0 direkt nach Reset loggen
    if (!batchLogged0) {
      logSnapshot(currentSeed, 0);
      batchLogged0 = true;
      if (batchSeedIndex < 10) saveBatchScreenshot();
    }

    // LOG_INTERVAL Schritte pro Frame ausführen, Aktivitätsmetriken dabei
    // akkumulieren. Die Screenshot-Prüfung läuft innerhalb der Schleife,
    // damit Schritte, die kein Vielfaches von LOG_INTERVAL sind (z. B. 5000),
    // nicht verpasst werden.
    for (int i = 0; i < LOG_INTERVAL; i++) {
      antStep();
      objStep();
      accumulateMetrics();
      if (batchSeedIndex < 10) {
        for (int s : SCREENSHOT_STEPS) {
          if (antStepCount == s) saveBatchScreenshot();
        }
      }
    }

    // Snapshot alle LOG_INTERVAL Schritte loggen (setzt Akkumulatoren intern zurück)
    logSnapshot(currentSeed, antStepCount);

    // Seed weiterschalten, wenn dieser Lauf fertig ist
    if (antStepCount >= MAX_STEPS) {
      // PNG für die ersten N_SAVE Seeds speichern
      if (batchSeedIndex < N_SAVE) {
        // Vor dem Speichern einen Frame rendern
        background(0.0, 0.0, 0.1);
        pushMatrix(); translate(0, HUD_H); drawGridPanel(antGrid, false); if (showAgents) drawAntsLayer(); popMatrix();
        stroke(0.0, 0.0, 0.3); strokeWeight(1); line(panelW + PADDING/2, HUD_H, panelW + PADDING/2, HUD_H + panelH);
        pushMatrix(); translate(panelW + PADDING, HUD_H); drawGridPanel(objGrid, true); if (showAgents) drawObjectsLayer(); popMatrix();
        drawHUD(); drawDataStrip();
        save("frames/seed_" + currentSeed + "_step" + antStepCount + ".png");
        println("Saved PNG for seed " + currentSeed);
      }
      batchSeedIndex++;
      if (batchSeedIndex >= NUM_SEEDS) {
        closeLogging();
        noLoop();
        println("Batch complete.");
        return;
      }
      currentSeed = INITIAL_SEED + batchSeedIndex;
      resetAll();
    }
    return;  // normales Rendering im Batch-Modus überspringen
  }

  // Screenshot bei Schritt 0 (Anfangszustand, einmalig)
  if (antStepCount == 0 && !pendingScreenshot && !step0ScreenshotDone) {
    pendingScreenshot = true;
    pendingScreenshotName = "frames/screenshot_seed" + currentSeed + "_step0.png";
    step0ScreenshotDone = true;
  }

  if (!paused) {
    int deactSum = 0;
    for (int i = 0; i < stepsPerFrame; i++) {
      antStep();
      objStep();
      deactSum += deactivatedThisStep;
      for (int s : SCREENSHOT_STEPS) {
        if (antStepCount == s) {
          pendingScreenshot = true;
          pendingScreenshotName = "frames/screenshot_seed" + currentSeed + "_step" + s + ".png";
        }
      }
    }
    carryHistory[carryHistoryPtr]  = countLoaded();
    carryHistoryPtr = (carryHistoryPtr + 1) % CARRY_HISTORY_LEN;
    activeHistory[activeHistoryPtr] = (float) deactSum / stepsPerFrame;
    activeHistoryPtr = (activeHistoryPtr + 1) % CARRY_HISTORY_LEN;
  }

  if (viewMode == 'B') {
    pushMatrix();
    translate(0, HUD_H);
    drawGridPanel(antGrid, false);
    if (showAgents) drawAntsLayer();
    popMatrix();

    stroke(0.0, 0.0, 0.3);
    strokeWeight(1);
    line(panelW + PADDING / 2, HUD_H, panelW + PADDING / 2, HUD_H + panelH);

    pushMatrix();
    translate(panelW + PADDING, HUD_H);
    drawGridPanel(objGrid, true);
    if (showAgents) drawObjectsLayer();
    popMatrix();

  } else if (viewMode == '1') {
    pushMatrix();
    translate(0, HUD_H);
    drawGridPanelFullscreen(antGrid, false);
    if (showAgents) drawAntsLayerFullscreen();
    popMatrix();

  } else if (viewMode == '2') {
    pushMatrix();
    translate(0, HUD_H);
    drawGridPanelFullscreen(objGrid, true);
    if (showAgents) drawObjectsLayerFullscreen();
    popMatrix();
  }

  drawHUD();
  drawDataStrip();
  if (pendingScreenshot) {
    boolean prevAgents = showAgents;
    showAgents = false;
    drawHUD();
    drawDataStrip();
    saveFrame(pendingScreenshotName);
    println("Screenshot saved: " + pendingScreenshotName);
    showAgents = prevAgents;
    pendingScreenshot = false;
  step0ScreenshotDone = false;
  }
}

// ─── Farb-Helper: liefert hue für eine object ID ─────────────────────
float hueOf(int id) {
  return clusterHue[objLabel[id]];
}

// ─── Grid-Rendering (split panel) ─────────────────────────────────────────
void drawGridPanel(int[] grid, boolean isObjAlgo) {
  for (int x = 0; x < GRID_SIZE; x++) {
    for (int y = 0; y < GRID_SIZE; y++) {
      int id = grid[idx(x, y)];
      int px = x * CELL_SIZE;
      int py = y * CELL_SIZE;

      if (id != -1) {
        if (isObjAlgo && isActive[id] && !showAgents) continue;
        float sat = (isObjAlgo && isActive[id]) ? 1.0 : 0.82;
        float bri = (isObjAlgo && isActive[id]) ? 1.0 : 0.92;
        fill(hueOf(id), sat, bri);
        noStroke();
        rect(px, py, CELL_SIZE, CELL_SIZE);
      } else {
        noFill();
        stroke(0.0, 0.0, 0.16);
        strokeWeight(0.4);
        rect(px, py, CELL_SIZE, CELL_SIZE);
      }
    }
  }
}

// ─── Ant-Layer (split panel) ──────────────────────────────────────────────
void drawAntsLayer() {
  for (int i = 0; i < NUM_ANTS; i++) {
    int px = antX[i] * CELL_SIZE + CELL_SIZE / 2;
    int py = antY[i] * CELL_SIZE + CELL_SIZE / 2;

    if (antLoaded[i]) {
      noFill();
      stroke(0.08, 1.0, 1.0);
      strokeWeight(2.0);
      ellipse(px, py, ACTIVE_R * 2 + 3, ACTIVE_R * 2 + 3);

      fill(hueOf(antCarried[i]), 0.9, 1.0);
      noStroke();
      ellipse(px, py, ACTIVE_R * 2, ACTIVE_R * 2);

      fill(0.0, 0.0, 1.0);
      noStroke();
      ellipse(px, py, ANT_R, ANT_R);
    } else {
      fill(0.0, 0.0, 1.0);
      noStroke();
      ellipse(px, py, ANT_R * 2, ANT_R * 2);
    }
  }
}

// ─── Marker für aktive Objekte (split panel) ─────────────────────────────────
void drawObjectsLayer() {
  for (int slot = 0; slot < NUM_ACTIVE; slot++) {
    if (activeIds[slot] == -1) continue;
    int px = activeX[slot] * CELL_SIZE + CELL_SIZE / 2;
    int py = activeY[slot] * CELL_SIZE + CELL_SIZE / 2;

    noFill();
    stroke(0.0, 0.0, 1.0, 0.25);
    strokeWeight(1.5);
    ellipse(px, py, ACTIVE_R * 2 + 3, ACTIVE_R * 2 + 3);
  }
}

// ─── Vollbild-Varianten ─────────────────────────────────────────────────
int fsCell() { return CELL_SIZE * 2; }

void drawGridPanelFullscreen(int[] grid, boolean isObjAlgo) {
  int cs = fsCell();
  for (int x = 0; x < GRID_SIZE; x++) {
    for (int y = 0; y < GRID_SIZE; y++) {
      int id = grid[idx(x, y)];
      int px = x * cs;
      int py = y * cs;

      if (id != -1) {
        if (isObjAlgo && isActive[id] && !showAgents) continue;
        float sat = (isObjAlgo && isActive[id]) ? 1.0 : 0.82;
        float bri = (isObjAlgo && isActive[id]) ? 1.0 : 0.92;
        fill(hueOf(id), sat, bri);
        noStroke();
        rect(px, py, cs, cs);
      } else {
        noFill();
        stroke(0.0, 0.0, 0.16);
        strokeWeight(0.4);
        rect(px, py, cs, cs);
      }
    }
  }
}

void drawAntsLayerFullscreen() {
  int cs = fsCell();
  for (int i = 0; i < NUM_ANTS; i++) {
    int px = antX[i] * cs + cs / 2;
    int py = antY[i] * cs + cs / 2;

    if (antLoaded[i]) {
      noFill();
      stroke(0.08, 1.0, 1.0);
      strokeWeight(2.5);
      ellipse(px, py, 18, 18);

      fill(hueOf(antCarried[i]), 0.9, 1.0);
      noStroke();
      ellipse(px, py, 14, 14);

      fill(0.0, 0.0, 1.0);
      noStroke();
      ellipse(px, py, 6, 6);
    } else {
      fill(0.0, 0.0, 1.0);
      noStroke();
      ellipse(px, py, 8, 8);
    }
  }
}

void drawObjectsLayerFullscreen() {
  int cs = fsCell();
  for (int slot = 0; slot < NUM_ACTIVE; slot++) {
    if (activeIds[slot] == -1) continue;
    int px = activeX[slot] * cs + cs / 2;
    int py = activeY[slot] * cs + cs / 2;

    noFill();
    stroke(0.0, 0.0, 1.0, 0.25);
    strokeWeight(2.0);
    ellipse(px, py, 18, 18);
  }
}

// ─── HUD ─────────────────────────────────────────────────────────────────
void drawHUD() {
  fill(0.0, 0.0, 0.07);
  noStroke();
  rect(0, 0, width, HUD_H);

  stroke(0.0, 0.0, 0.3);
  strokeWeight(1);
  line(0, HUD_H, width, HUD_H);

  int lx = 12;                    // linke Spalte (ant)
  int rx = panelW + PADDING + 12; // rechte Spalte (obj)

  // ── Titel ────────────────────────────────────────────────────────────
  if (viewMode == 'B') {
    fill(0.6, 0.5, 0.9);   text("ANT ALGORITHM",    lx, 17);
    fill(0.15, 0.6, 0.95); text("OBJECT ALGORITHM", rx, 17);
  } else if (viewMode == '1') {
    fill(0.6, 0.5, 0.9);   text("ANT ALGORITHM  [fullscreen]",    lx, 17);
  } else {
    fill(0.15, 0.6, 0.95); text("OBJECT ALGORITHM  [fullscreen]", lx, 17);
  }

  // ── Cluster-Legende (oben rechts) ────────────────────────────────────────
  int legendX = width - (NUM_CLUSTERS * 22) - 10;
  for (int c = 0; c < NUM_CLUSTERS; c++) {
    fill(clusterHue[c], 0.85, 0.95);
    noStroke();
    rect(legendX + c * 22, 6, 16, 16);
    fill(0.0, 0.0, 0.7);
    text("" + (c + 1), legendX + c * 22 + 4, 19);
  }

  // ── Schrittzähler + PAUSED ─────────────────────────────────────────────
  fill(0.15, 0.55, 1.0);
  text("Steps: " + antStepCount, lx, 35);
  text("Steps: " + objStepCount, rx, 35);

  fill(paused ? color(0.08, 0.9, 1.0) : color(0.35, 0.8, 1.0));
  text(paused ? "PAUSED" : "RUNNING", 200, 35);

  // ── Ant: Anzahl tragend ───────────────────────────────────────────────
  int loaded = countLoaded();
  fill(map(loaded, 0, NUM_ANTS, 0.55, 0.08), 0.8, 1.0);
  text("Carrying: " + loaded, lx, 53);

  // ── Obj: Anzahl aktiv ─────────────────────────────────────────────────
  fill(0.15, 0.7, 1.0);
  text("Active: " + countActive() + "   not dropped: " + notDroppedCount + "   moved: " + movedCount
       + "   stayed passive: " + stayedPassiveCount + "   rejected: " + activationRejectedThisStep, rx, 53);
  fill(0.0, 0.0, 0.55);

  // ── Tempo ─────────────────────────────────────────────────────────────
  if (typing) {
    fill(0.15, 0.9, 1.0);
    String cursor = (frameCount % 30 < 15) ? "|" : " ";
    text("Speed [ENTER confirm, ESC cancel]: " + typedInput + cursor, lx, 71);
  } else {
    fill(0.0, 0.0, 0.6);
    text("Speed: " + stepsPerFrame + " steps/frame  (+/- or T)", lx, 71);
  }

  fill(0.0, 0.0, 0.38);
  text("SPACE pause  N step  R reset  S new seed  1/2/B view  +/- speed  T type  A agents", lx, 87);
  text("seed: " + currentSeed, width - 90, 87);
}


// ─── Reine Statistikleiste für Screenshots (ohne Graphen) ─────────────────
void drawStatsStrip() {
  int sy = HUD_H + panelH;
  int lx = 12;
  int rx = panelW + PADDING + 12;

  fill(0.0, 0.0, 0.05);
  noStroke();
  rect(0, sy, width, 110);
  stroke(0.0, 0.0, 0.3);
  strokeWeight(1);
  line(0, sy, width, sy);
  line(panelW + PADDING / 2, sy, panelW + PADDING / 2, sy + 110);

  refreshClusterStats();

  int ty = sy + 18;
  drawClusterBlock(lx, ty, antTotalClustersVN, antClusterCountsVN, antTotalNoiseVN, antNoiseCountsVN,
                           antTotalClustersMO, antClusterCountsMO, antTotalNoiseMO, antNoiseCountsMO,
                           antARIVN, antARIMO);
  drawClusterBlock(rx, ty, objTotalClustersVN, objClusterCountsVN, objTotalNoiseVN, objNoiseCountsVN,
                           objTotalClustersMO, objClusterCountsMO, objTotalNoiseMO, objNoiseCountsMO,
                           objARIVN, objARIMO);
}

// ─── Datenleiste ──────────────────────────────────────────────────────────
void drawDataStrip() {
  int sy = HUD_H + panelH;
  int lx = 12;
  int rx = panelW + PADDING + 12;

  fill(0.0, 0.0, 0.05);
  noStroke();
  rect(0, sy, width, DATA_H);
  stroke(0.0, 0.0, 0.3);
  strokeWeight(1);
  line(0, sy, width, sy);
  line(panelW + PADDING / 2, sy, panelW + PADDING / 2, sy + DATA_H);

  refreshClusterStats();

  int lineH = 20;
  int ty    = sy + 18;

  drawClusterBlock(lx, ty, antTotalClustersVN, antClusterCountsVN, antTotalNoiseVN, antNoiseCountsVN,
                           antTotalClustersMO, antClusterCountsMO, antTotalNoiseMO, antNoiseCountsMO,
                           antARIVN, antARIMO);
  drawClusterBlock(rx, ty, objTotalClustersVN, objClusterCountsVN, objTotalNoiseVN, objNoiseCountsVN,
                           objTotalClustersMO, objClusterCountsMO, objTotalNoiseMO, objNoiseCountsMO,
                           objARIVN, objARIMO);

  drawCarryGraph(lx, sy + 125, panelW - 24, DATA_H - 135);
  drawActiveGraph(rx, sy + 125, panelW - 24, DATA_H - 135);
}

// ─── Cluster-Statistik neu berechnen (beide Konnektivitaeten) ────────────
// Wird von drawStatsStrip() und drawDataStrip() aufgerufen und rechnet nur,
// wenn seit der letzten Berechnung CLUSTER_CHECK_INTERVAL Schritte vergangen
// sind. Vier Durchlaeufe: {ACC, AOC} x {von Neumann, Moore}.
int sumCounts(int[] a) {
  int t = 0;
  for (int c = 0; c < NUM_CLUSTERS; c++) t += a[c];
  return t;
}

void refreshClusterStats() {
  if (antStepCount - lastClusterCalcStep < CLUSTER_CHECK_INTERVAL
      && lastClusterCalcStep >= 0) return;

  computeClusterStatsGrid(antGrid, null,     antClusterCountsVN, antNoiseCountsVN, false);
  computeClusterStatsGrid(antGrid, null,     antClusterCountsMO, antNoiseCountsMO, true);
  computeClusterStatsGrid(objGrid, isActive, objClusterCountsVN, objNoiseCountsVN, false);
  computeClusterStatsGrid(objGrid, isActive, objClusterCountsMO, objNoiseCountsMO, true);

  antTotalClustersVN = sumCounts(antClusterCountsVN);
  antTotalNoiseVN    = sumCounts(antNoiseCountsVN);
  antTotalClustersMO = sumCounts(antClusterCountsMO);
  antTotalNoiseMO    = sumCounts(antNoiseCountsMO);
  objTotalClustersVN = sumCounts(objClusterCountsVN);
  objTotalNoiseVN    = sumCounts(objNoiseCountsVN);
  objTotalClustersMO = sumCounts(objClusterCountsMO);
  objTotalNoiseMO    = sumCounts(objNoiseCountsMO);

  // ARI ueber dieselben Funktionen wie der CSV-Export (Logging.pde),
  // damit die Anzeige exakt den Spalten ari_vn / ari_moore entspricht.
  antARIVN = computeARI(assignClusters(antGrid, null,     false, MIN_CLUSTER_SIZE));
  antARIMO = computeARI(assignClusters(antGrid, null,     true,  MIN_CLUSTER_SIZE));
  objARIVN = computeARI(assignClusters(objGrid, isActive, false, MIN_CLUSTER_SIZE));
  objARIMO = computeARI(assignClusters(objGrid, isActive, true,  MIN_CLUSTER_SIZE));

  lastClusterCalcStep = antStepCount;
}

// ─── Vier Zeilen je Panel: N4/N8 x clusters/noise ────────────────────────
void drawClusterBlock(int x, int y,
                      int clVN, int[] clArrVN, int nsVN, int[] nsArrVN,
                      int clMO, int[] clArrMO, int nsMO, int[] nsArrMO,
                      float ariVN, float ariMO) {
  int lineH = 20;
  drawStatsRow(x, y,             clVN, clArrVN, "N4 clusters", false, "ARI " + nf(ariVN, 1, 3));
  drawStatsRow(x, y + lineH,     nsVN, nsArrVN, "N4 noise",    true,  "");
  drawStatsRow(x, y + 2 * lineH, clMO, clArrMO, "N8 clusters", false, "ARI " + nf(ariMO, 1, 3));
  drawStatsRow(x, y + 3 * lineH, nsMO, nsArrMO, "N8 noise",    true,  "");
}

// ─── Cluster-Statistik je Label (Grid-Version) ───────────────────────────────
// moore == false -> von Neumann (N4), nur kantenbenachbarte Zellen
// moore == true  -> Moore (N8), zusaetzlich diagonale Nachbarn
void computeClusterStatsGrid(int[] grid, boolean[] activeFlags,
                              int[] clusterCounts, int[] noiseCounts,
                              boolean moore) {
  for (int c = 0; c < NUM_CLUSTERS; c++) { clusterCounts[c] = 0; noiseCounts[c] = 0; }
  boolean[] visited = new boolean[GRID_SIZE * GRID_SIZE];
  int[] qx = new int[NUM_OBJECTS]; int[] qy = new int[NUM_OBJECTS];

  for (int x = 0; x < GRID_SIZE; x++) {
    for (int y = 0; y < GRID_SIZE; y++) {
      int id = grid[idx(x, y)];
      if (id == -1) continue;
      if (activeFlags != null && activeFlags[id]) continue;
      if (visited[idx(x, y)]) continue;

      int head = 0, tail = 0;
      qx[tail] = x; qy[tail] = y; tail++;
      visited[idx(x, y)] = true;
      int[] memberIds = new int[NUM_OBJECTS]; int memberCount = 0;

      while (head < tail) {
        int cx = qx[head], cy = qy[head]; head++;
        int cid = grid[idx(cx, cy)];
        if (cid != -1 && (activeFlags == null || !activeFlags[cid]))
          memberIds[memberCount++] = cid;
        for (int dx = -1; dx <= 1; dx++) {
          for (int dy = -1; dy <= 1; dy++) {
            if (dx == 0 && dy == 0) continue;
            if (!moore && dx != 0 && dy != 0) continue;   // von Neumann: keine Diagonalen
            int nx = (cx + dx + GRID_SIZE) % GRID_SIZE;
            int ny = (cy + dy + GRID_SIZE) % GRID_SIZE;
            int nid = grid[idx(nx, ny)];
            if (nid == -1) continue;
            if (activeFlags != null && activeFlags[nid]) continue;
            if (visited[idx(nx, ny)]) continue;
            visited[idx(nx, ny)] = true;
            qx[tail] = nx; qy[tail] = ny; tail++;
          }
        }
      }
      // Nach Mehrheits-Label zuordnen
      if (memberCount == 0) continue;
      int[] labelVotes = new int[NUM_CLUSTERS];
      for (int m = 0; m < memberCount; m++) labelVotes[objLabel[memberIds[m]]]++;
      int majorLabel = 0;
      for (int c = 1; c < NUM_CLUSTERS; c++) if (labelVotes[c] > labelVotes[majorLabel]) majorLabel = c;
      if (memberCount >= MIN_CLUSTER_SIZE) clusterCounts[majorLabel]++;
      else for (int m = 0; m < memberCount; m++) noiseCounts[objLabel[memberIds[m]]]++;
    }
  }
}

// ─── Liniengraph: tragende Ameisen ─────────────────────────────────────────────
void drawCarryGraph(int gx, int gy, int gw, int gh) {
  fill(0.0, 0.0, 0.08); noStroke(); rect(gx, gy, gw, gh);
  stroke(0.0, 0.0, 0.3); strokeWeight(1); noFill(); rect(gx, gy, gw, gh);
  fill(0.6, 0.5, 0.9); noStroke(); text("carrying ants", gx + 4, gy + 11);
  stroke(0.0, 0.0, 0.25); strokeWeight(0.5); line(gx, gy + 2, gx + gw, gy + 2);
  fill(0.0, 0.0, 0.35); noStroke(); text("" + NUM_ANTS, gx + gw - 22, gy + 11);
  stroke(0.6, 0.8, 1.0); strokeWeight(1.2); noFill(); beginShape();
  for (int i = 0; i < CARRY_HISTORY_LEN; i++) {
    int ci = (carryHistoryPtr + i) % CARRY_HISTORY_LEN;
    float px = gx + map(i, 0, CARRY_HISTORY_LEN - 1, 0, gw);
    float py = gy + gh - map(carryHistory[ci], 0, NUM_ANTS, 0, gh - 4);
    vertex(px, py);
  }
  endShape();
}

// ─── Liniengraph: Turnover (AOC), Deaktivierungen pro Schritt ────────────
void drawActiveGraph(int gx, int gy, int gw, int gh) {
  fill(0.0, 0.0, 0.08); noStroke(); rect(gx, gy, gw, gh);
  stroke(0.0, 0.0, 0.3); strokeWeight(1); noFill(); rect(gx, gy, gw, gh);
  fill(0.15, 0.6, 0.95); noStroke(); text("turnover (deact/step)", gx + 4, gy + 11);

  // Dynamische y-Skala: Maximum der sichtbaren History (mindestens 0.5)
  float maxVal = 0.5;
  for (int i = 0; i < CARRY_HISTORY_LEN; i++) maxVal = max(maxVal, activeHistory[i]);

  stroke(0.0, 0.0, 0.25); strokeWeight(0.5); line(gx, gy + 2, gx + gw, gy + 2);
  fill(0.0, 0.0, 0.35); noStroke(); text(nf(maxVal, 1, 2), gx + gw - 34, gy + 11);
  stroke(0.15, 0.8, 1.0); strokeWeight(1.2); noFill(); beginShape();
  for (int i = 0; i < CARRY_HISTORY_LEN; i++) {
    int ci = (activeHistoryPtr + i) % CARRY_HISTORY_LEN;
    float px = gx + map(i, 0, CARRY_HISTORY_LEN - 1, 0, gw);
    float py = gy + gh - map(activeHistory[ci], 0, maxVal, 0, gh - 4);
    vertex(px, py);
  }
  endShape();
}

// ─── Statistik-Zeile mit Farbblöcken je Cluster ─────────────────────────────
void drawStatsRow(int x, int y, int total, int[] perLabel, String label, boolean isNoise) {
  drawStatsRow(x, y, total, perLabel, label, isNoise, "");
}

// suffix wird rechts neben den Farbbloecken ausgegeben (z. B. der ARI).
void drawStatsRow(int x, int y, int total, int[] perLabel, String label,
                  boolean isNoise, String suffix) {
  fill(isNoise ? color(0.0, 0.0, 0.45) : color(0.0, 0.0, 0.65));
  text(label + ": " + total, x, y);
  int bx = x + 112; int bw = 14, bh = 13;
  for (int c = 0; c < NUM_CLUSTERS; c++) {
    fill(clusterHue[c], 0.8, 0.9); noStroke(); rect(bx, y - bh + 2, bw, bh);
    fill(0.0, 0.0, 0.1); text("" + (c + 1), bx + 3, y);
    fill(isNoise ? color(0.0, 0.0, 0.45) : color(0.0, 0.0, 0.65));
    text(": " + perLabel[c], bx + bw + 1, y);
    bx += 46;
  }
  if (suffix.length() > 0) {
    fill(0.0, 0.0, 0.75);
    text(suffix, x + 300, y);
  }
}

// ─── Mindestgröße einer Komponente, um als Cluster zu zählen ────────────
// Gilt einheitlich fuer die Bildschirmanzeige (computeClusterStatsGrid) und
// den CSV-Export (assignClusters in Logging.pde). Die im HUD gezeigten Werte
// entsprechen damit den Spalten clusters_vn bzw. clusters_moore.
static final int MIN_CLUSTER_SIZE = 4;

// ─── Tastatur ─────────────────────────────────────────────────────────────
void keyPressed() {
  if (typing) {
    if (key == ENTER || key == RETURN) {
      if (typedInput.length() > 0)
        stepsPerFrame = constrain(int(typedInput), MIN_SPF, MAX_SPF);
      typing = false; typedInput = "";

    } else if (key == ESC) {
      typing = false; typedInput = "";
      key = 0;

    } else if (key == BACKSPACE) {
      if (typedInput.length() > 0)
        typedInput = typedInput.substring(0, typedInput.length() - 1);

    } else if (key >= '0' && key <= '9' && typedInput.length() < 4) {
      typedInput += key;
    }
    return;
  }

  if      (key == ' ')             paused = !paused;
  else if (key == 'n' || key=='N') { if (paused) { antStep(); objStep(); } }
  else if (key == 'r' || key=='R') resetAll();
  else if (key == 's' || key=='S') { currentSeed++; resetAll(); }
  else if (key == '1')             viewMode = '1';
  else if (key == '2')             viewMode = '2';
  else if (key == 'b' || key=='B') viewMode = 'B';
  else if (key == '+' || key=='=') stepsPerFrame = min(stepsPerFrame + 5, MAX_SPF);
  else if (key == '-')             stepsPerFrame = max(stepsPerFrame - 5, MIN_SPF);
  else if (key == 't' || key=='T') { typing = true; typedInput = ""; }
  else if (key == 'a' || key=='A') showAgents = !showAgents;
  else if (key == 'p' || key=='P') { save("screenshot_seed" + currentSeed + "_step" + antStepCount + ".png"); println("Screenshot saved."); }
}
