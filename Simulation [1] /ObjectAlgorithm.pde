// ═══════════════════════════════════════════════════════════════════════════
//  ObjectAlgorithm.pde  —  Ameisenloser Algorithmus mit aktiven Objekten
//
//  Funktionsweise:
//  - NUM_ACTIVE (50) Objekte sind aktiv, während der Rest passiv ist.
//  - Jeden Tick prüft jedes aktive Objekt zuerst seine Drop-Regel und macht
//    danach einen Zufallslauf-Schritt.
//  - Zellexklusivität ist gelockert: aktive Objekte dürfen über passive
//    Objekte "drüberlaufen" (das passive Objekt behält seine Zelle), sich
//    dort aber nicht niederlassen. Die Drop-Regel wird nur geprüft, wenn die
//    aktuelle Zelle frei ist, das Objekt also nicht gerade auf einem
//    passiven steht; sonst macht es im nächsten Tick einfach wieder einen
//    Zufallslauf-Schritt.
//  - Drop-Regel: die Ähnlichkeitsfunktion f(o) entscheidet probabilistisch
//    über die Deaktivierung (dieselbe K_D-Formel wie beim ACC-Drop).
//  - Wird ein aktives Objekt passiv, wird sofort ein zufälliges passives
//    Objekt (gleichverteilt aus allen Kandidaten) aktiviert.
//
//  Arbeitet ausschließlich auf objGrid.
// ═══════════════════════════════════════════════════════════════════════════

// ─── Zustand aktiver Objekte ─────────────────────────────────────────────────
// activeIds[slot]   : object ID im aktiven slot (-1 = leer)
// activeX/Y[slot]   : aktuelle Position von aktiven Objekten
// underId[slot]     : passives Objekt, auf dem das aktive gerade steht
//                     (-1 = keins). Solange es auf einem passiven Objekt
//                     steht, ist das aktive Objekt NICHT in objGrid
//                     eingetragen; das passive Objekt behält die Zelle.
int[]     activeIds   = new int[NUM_ACTIVE];
int[]     activeX     = new int[NUM_ACTIVE];
int[]     activeY     = new int[NUM_ACTIVE];
int[]     underId     = new int[NUM_ACTIVE];

// Schneller Lookup: isActive[objectId] = true, falls das Objekt aktiv ist
boolean[] isActive          = new boolean[NUM_OBJECTS];
long[]    activeObjectSince = new long[NUM_OBJECTS];  // Schritt, an dem aktiviert wurde

long objStepCount        = 0;  // steps der (AOC-) Simulation
int  notDroppedCount     = 0;  // aktive Objekte die aktiv auch im nächsten Schritt
int  movedCount          = 0;  // aktive Objekte die tatsächlich sich bewegt haben
int  activatedThisStep   = 0;  // in diesem Schritt neu aktivierte Objekte
int  deactivatedThisStep = 0;  // in diesem Schritt deaktivierte (gedroppte) Objekte
int  stayedPassiveCount  = 0;  // passive Objekte, die in diesem Schritt nicht aktiviert wurden

// ─── Aktivzeit-Akkumulatoren (werden jedes LOG_INTERVAL zurückgesetzt) ────
long activeDurationAccum = 0;  // Summe der abgeschlossenen Aktivzeiten in diesem Intervall
int  activeDurationCount = 0;  // Anzahl abgeschlossener Deaktivierungs-Ereignisse

// ─── Initialisierung ──────────────────────────────────────────────────────────
void initObjectAlgorithm() {
  for (int i = 0; i < NUM_OBJECTS; i++) {
    isActive[i]          = false;
    activeObjectSince[i] = 0;
  }
  for (int i = 0; i < NUM_ACTIVE; i++) {
    activeIds[i] = -1;
    underId[i]   = -1;
  }

  objStepCount        = 0;
  notDroppedCount     = 0;
  movedCount          = 0;
  activatedThisStep   = 0;
  stayedPassiveCount  = 0;
  activeDurationAccum = 0;
  activeDurationCount = 0;
  activateInitial();
}

// NUM_ACTIVE (50) von 200 Objekten werden random aktiviert
void activateInitial() {
  int[] posX = new int[NUM_OBJECTS];
  int[] posY = new int[NUM_OBJECTS];
  for (int x = 0; x < GRID_SIZE; x++) {
    for (int y = 0; y < GRID_SIZE; y++) {
      int id = objGrid[idx(x, y)];
      if (id != -1) {
        posX[id] = x;
        posY[id] = y;
      }
    }
  }

  // object indices mischen (Fisher-Yates), dann die ersten NUM_ACTIVE aktivieren
  int[] ids = new int[NUM_OBJECTS];
  for (int i = 0; i < NUM_OBJECTS; i++) ids[i] = i;
  for (int i = NUM_OBJECTS - 1; i > 0; i--) {
    int j = int(objRandom(i + 1));
    int tmp = ids[i]; ids[i] = ids[j]; ids[j] = tmp;
  }

  int activated = 0;
  for (int i = 0; i < NUM_OBJECTS && activated < NUM_ACTIVE; i++) {
    int id = ids[i];
    activateObject(id, posX[id], posY[id], activated);
    activated++;
  }
}

// ─── Ein Tick des Object-Algorithmus ────────────────────────────────────────────
void objStep() {
  notDroppedCount      = 0;
  movedCount           = 0;
  activatedThisStep    = 0;
  deactivatedThisStep  = 0;
  for (int slot = 0; slot < NUM_ACTIVE; slot++) {
    if (activeIds[slot] == -1) continue;
    updateActiveObject(slot);
  }
  stayedPassiveCount = (NUM_OBJECTS - countActive()) - activatedThisStep;
  objStepCount++;
}

void updateActiveObject(int slot) {
  int id = activeIds[slot];
  int x  = activeX[slot];
  int y  = activeY[slot];

  // ── Drop-Regel: nur geprüft, wenn die aktuelle Zelle frei ist ───────────
  // Steht das Objekt auf einem passiven Objekt, kann es sich hier nicht
  // niederlassen; die Drop-Prüfung entfällt und es macht diesen Tick
  // einfach wieder einen Zufallslauf-Schritt.
  if (underId[slot] == -1) {
    float f        = lookAround(objGrid, id, x, y, isActive);
    float dropProb = pow(f / (K_D + f), 2);

    if (objRandom(1.0) < dropProb) {
      deactivateAndReplace(slot);
      return;
    }
  }

  // ── Zufallslauf ───────────────────────────────────────────────────────
  notDroppedCount++;
  int dx  = int(objRandom(3)) - 1;
  int dy  = int(objRandom(3)) - 1;
  int nx  = (x + dx + GRID_SIZE) % GRID_SIZE;
  int ny  = (y + dy + GRID_SIZE) % GRID_SIZE;

  // Zellen mit einem anderen aktiven Objekt sind blockiert (fängt auch dx=dy=0 ab)
  if (activeSlotAt(nx, ny) != -1) return;

  int targetId = objGrid[idx(nx, ny)];
  if (targetId == -1) {
    // Auf leere Zelle ziehen
    leaveCurrentCell(slot);
    objGrid[idx(nx, ny)] = id;
    underId[slot] = -1;
    activeX[slot] = nx;
    activeY[slot] = ny;
    movedCount++;
  } else {
    // Über das passive Objekt drüberlaufen; es behält seine Zelle.
    // Immer erlaubt — spiegelt den Ant-Algorithmus, bei dem eine Ameise
    // auf einer belegten Zelle stehen darf, dort aber nicht ablegen kann.
    leaveCurrentCell(slot);
    underId[slot] = targetId;
    activeX[slot] = nx;
    activeY[slot] = ny;
    movedCount++;
  }
}

// Entfernt das aktive Objekt in `slot` aus seiner aktuellen Zelle in objGrid.
// Steht es auf einem passiven Objekt, zeigt das Grid dieses Objekt bereits
// an und es ändert sich nichts.
void leaveCurrentCell(int slot) {
  if (underId[slot] == -1)
    objGrid[idx(activeX[slot], activeY[slot])] = -1;
}

// Slot-Index des aktiven Objekts an (x, y), oder -1 falls keins
int activeSlotAt(int x, int y) {
  for (int s = 0; s < NUM_ACTIVE; s++) {
    if (activeIds[s] != -1 && activeX[s] == x && activeY[s] == y) return s;
  }
  return -1;
}

// True, falls gerade ein aktives Objekt auf dem passiven Objekt `id` steht
boolean hasActiveOnTop(int id) {
  for (int s = 0; s < NUM_ACTIVE; s++) {
    if (activeIds[s] != -1 && underId[s] == id) return true;
  }
  return false;
}

// ─── Objekt im slot deaktivieren und ersetzen ────────────────────
void deactivateAndReplace(int slot) {
  int deactId = activeIds[slot];

  activeDurationAccum += objStepCount - activeObjectSince[deactId];
  activeDurationCount++;
  deactivatedThisStep++;
  isActive[deactId]    = false;
  activeIds[slot]      = -1;

  // Alle Objektpositionen aus dem Grid cachen
  int[] posX = new int[NUM_OBJECTS];
  int[] posY = new int[NUM_OBJECTS];
  for (int x = 0; x < GRID_SIZE; x++) {
    for (int y = 0; y < GRID_SIZE; y++) {
      int id = objGrid[idx(x, y)];
      if (id != -1) { posX[id] = x; posY[id] = y; }
    }
  }

  // Alle passiven Objekte ohne ein aktives Objekt darüber als Kandidaten
  // sammeln. Der Ersatz wird immer gleichverteilt aus allen gezogen.
  int[] passiveIds  = new int[NUM_OBJECTS];
  int   passiveCount = 0;
  for (int id = 0; id < NUM_OBJECTS; id++) {
    if (!isActive[id] && !hasActiveOnTop(id)) passiveIds[passiveCount++] = id;
  }

  if (passiveCount == 0) return;

  int chosen = passiveIds[int(objRandom(passiveCount))];
  activatedThisStep++;
  activateObject(chosen, posX[chosen], posY[chosen], slot);
}

// ─── Bestimmtes Objekt in bestimmten slot aktivieren ─────────────────────
void activateObject(int id, int x, int y, int slot) {
  activeIds[slot]        = id;
  activeX[slot]          = x;
  activeY[slot]          = y;
  underId[slot]          = -1;
  isActive[id]           = true;
  activeObjectSince[id]  = objStepCount;
}

// ─── Anzahl aktiver Objekte zählen ────────────────────────────────────────
int countActive() {
  int n = 0;
  for (int i = 0; i < NUM_ACTIVE; i++) {
    if (activeIds[i] != -1) n++;
  }
  return n;
}
