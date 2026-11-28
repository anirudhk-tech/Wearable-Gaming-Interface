// ============================================================
//  SUBWAY SURFERS  -  integrated into main app
//  Uses: currentDirection (LEFT/RIGHT/UP/DOWN), fsr, calibrated
//  from direction.pde / serial.pde
// ============================================================

// ---------- Subway: Screens ----------
final int SS_MENU = 0, SS_PLAY = 1, SS_OVER = 2, SS_SCORES = 3;
int ssState = SS_MENU;

// menu
String[] ssMenuItems = { "Play", "High Scores", "Back to Home" };
int ssMenuSel = 0;

// ---------- Subway: Player ----------
int   ssPlayerLane = 0;
float ssPlayerX, ssLaneLeftX, ssLaneRightX, ssGroundY;

final int SS_RUN = 0, SS_JUMP = 1, SS_DUCK = 2;
int   ssAction = SS_RUN;
float ssActionTimer = 0;
final float SS_JUMP_FRAMES = 36, SS_DUCK_FRAMES = 30;

// Hoverboard (FSR clench): brief invincibility
float ssHoverTimer = 0;
final float SS_HOVER_FRAMES = 150;

// ---------- Subway: Obstacles ----------
ArrayList<SSObstacle> ssObstacles = new ArrayList<SSObstacle>();
float ssSpawnTimer = 0, ssSpawnGap = 70, ssSpeed = 6;
int   ssScore = 0;
final int SS_BLOCK = 0, SS_HURDLE = 1, SS_HIGHBAR = 2;

// ---------- Subway: High scores ----------
IntList ssHighScores = new IntList();
final int SS_MAX_SCORES = 5;
final String SS_SCORE_FILE = "ss_highscores.txt";

// ---------- Subway: Viewport (drawn inside a sub-rect) ----------
int ssVx, ssVy, ssVw, ssVh;

// ---------- Subway: Head-tilt control timing ----------
int ssLastDirSent = 0;
int ssLastCtl = 0;

// ---------- Subway: FSR exit hold ----------
boolean ssFsrLock = false;
int ssFsrHeld = 0;

// ============================================================
void setupSS() {
  // viewport centered in the main window
  ssVw = 400;
  ssVh = 640;
  ssVx = (width - ssVw) / 2;
  ssVy = (height - ssVh) / 2 + 20;

  ssLaneLeftX  = ssVw * 0.30;
  ssLaneRightX = ssVw * 0.70;
  ssGroundY    = ssVh - 110;
  ssPlayerX    = ssLaneLeftX;

  ssState = SS_MENU;
  ssMenuSel = 0;
  ssFsrLock = false;
  ssFsrHeld = 0;

  ssLoadScores();
}

// ============================================================
//  MAIN DRAW  -  called from app.pde when activeWindow == 5
// ============================================================
void drawSS() {
  // --- title bar (drawn in main coords) ---
  fill(0);
  textAlign(LEFT, TOP);
  textSize(32);
  text("Subway Surfers", 120, 30);
  stroke(0);
  strokeWeight(2);
  line(40, 70, 310, 70);

  // --- handle sensor input ---
  ssControls();

  // --- draw viewport frame ---
  fill(30, 34, 48);
  stroke(0);
  strokeWeight(2);
  rect(ssVx, ssVy, ssVw, ssVh);

  // --- draw game inside viewport ---
  pushMatrix();
  translate(ssVx, ssVy);
  clip(0, 0, ssVw, ssVh);

  textAlign(CENTER, CENTER);

  if (ssState == SS_MENU)        ssDrawMenu();
  else if (ssState == SS_SCORES) ssDrawScores();
  else {
    // PLAY / OVER share the game scene
    ssDrawRoad();
    if (ssState == SS_PLAY) ssUpdateGame();
    ssDrawObstacles();
    ssDrawPlayer();
    ssDrawHud();
    if (ssState == SS_OVER) {
      ssOverlay("GAME OVER",
                "Score: " + ssScore + "   Best: " + ssBestScore(),
                "Tilt UP = play again  |  hold squeeze = exit");
    }
  }

  noClip();
  popMatrix();

  // --- hint below viewport ---
  textAlign(CENTER, CENTER);
  textSize(16);
  fill(180);
  text("Tilt L/R = lane  |  back = jump  |  fwd = duck  |  hold squeeze to exit",
       width / 2, ssVy + ssVh + 24);
}

// ============================================================
//  SENSOR CONTROLS  -  map currentDirection + fsr to game cmds
// ============================================================
void ssControls() {
  // --- FSR hold-to-exit ---
  if (fsr <= 200) { ssFsrLock = false; ssFsrHeld = 0; }
  else if (!ssFsrLock) {
    if (ssFsrHeld == 0) ssFsrHeld = millis();
    if (millis() - ssFsrHeld > EXIT_HOLD_MS) {
      activeWindow = 0;
      ssFsrLock = true;
      ssFsrHeld = 0;
      return;
    }
  }

  if (!calibrated) return;

  // --- FSR quick press -> select in menu, hoverboard in game ---
  if (fsr > 150 && !ssFsrLock) {
    if (ssState == SS_MENU) {
      ssFsrLock = true;
      ssChooseMenu();
      return;
    } else if (ssState == SS_OVER) {
      ssFsrLock = true;
      ssStartGame();
      return;
    } else if (ssState == SS_SCORES) {
      ssFsrLock = true;
      ssState = SS_MENU;
      return;
    } else if (ssState == SS_PLAY) {
      ssCommand("HOVER");
    }
  }

  // --- Head tilt -> commands (with repeat rate limiting) ---
  String cmd = null;
  if (currentDirection == RIGHT)     cmd = "RIGHT";
  else if (currentDirection == LEFT) cmd = "LEFT";
  else if (currentDirection == UP)   cmd = "UP";
  else if (currentDirection == DOWN) cmd = "DOWN";

  if (cmd == null) { ssLastDirSent = NEUTRAL; return; }

  if (currentDirection != ssLastDirSent || millis() - ssLastCtl > 200) {
    ssLastDirSent = currentDirection;
    ssLastCtl = millis();
    ssCommand(cmd);
  }
}

// ============================================================
//  COMMAND ROUTER
// ============================================================
void ssCommand(String cmd) {
  if (ssState == SS_MENU) {
    if (cmd.equals("UP"))    ssMenuSel = (ssMenuSel + ssMenuItems.length - 1) % ssMenuItems.length;
    if (cmd.equals("DOWN"))  ssMenuSel = (ssMenuSel + 1) % ssMenuItems.length;
    return;
  }
  if (ssState == SS_SCORES) return;
  if (ssState == SS_OVER) {
    if (cmd.equals("UP")) ssStartGame();
    return;
  }
  // SS_PLAY
  switch (cmd) {
    case "LEFT":  ssPlayerLane = 0; break;
    case "RIGHT": ssPlayerLane = 1; break;
    case "UP":    if (ssAction == SS_RUN) { ssAction = SS_JUMP; ssActionTimer = SS_JUMP_FRAMES; } break;
    case "DOWN":  if (ssAction == SS_RUN) { ssAction = SS_DUCK; ssActionTimer = SS_DUCK_FRAMES; } break;
    case "HOVER": ssHoverTimer = SS_HOVER_FRAMES; break;
  }
}

// ============================================================
//  MENU / SCORES screens
// ============================================================
void ssDrawMenu() {
  fill(80, 200, 255);
  textSize(32);
  text("SUBWAY SURFERS", ssVw/2, 90);
  fill(170);
  textSize(13);
  text("2-lane endless runner", ssVw/2, 125);

  for (int i = 0; i < ssMenuItems.length; i++) {
    boolean sel = (i == ssMenuSel);
    fill(sel ? color(255) : color(140));
    textSize(sel ? 26 : 20);
    text((sel ? "> " : "") + ssMenuItems[i] + (sel ? " <" : ""),
         ssVw/2, 220 + i * 55);
  }

  fill(130);
  textSize(12);
  text("Tilt UP/DOWN to choose  |  squeeze to select", ssVw/2, ssVh - 40);
}

void ssDrawScores() {
  fill(255, 210, 70);
  textSize(30);
  text("HIGH SCORES", ssVw/2, 90);

  if (ssHighScores.size() == 0) {
    fill(160); textSize(16);
    text("No scores yet!", ssVw/2, 260);
  } else {
    for (int i = 0; i < ssHighScores.size(); i++) {
      fill(i == 0 ? color(255, 215, 80) : color(230));
      textSize(22);
      text((i + 1) + ".     " + ssHighScores.get(i), ssVw/2, 170 + i * 44);
    }
  }
  fill(130); textSize(13);
  text("Squeeze to go back", ssVw/2, ssVh - 50);
}

void ssChooseMenu() {
  if (ssMenuSel == 0) ssStartGame();
  else if (ssMenuSel == 1) ssState = SS_SCORES;
  else activeWindow = 0;   // "Back to Home"
}

// ============================================================
//  GAME DRAWING
// ============================================================
void ssDrawRoad() {
  stroke(70, 76, 96);
  strokeWeight(4);
  float midX = ssVw / 2;
  for (int y = (frameCount * int(max(ssSpeed, 2))) % 40 - 40; y < ssVh; y += 40)
    line(midX, y, midX, y + 20);
  noStroke();
}

void ssDrawPlayer() {
  float targetX = (ssPlayerLane == 0) ? ssLaneLeftX : ssLaneRightX;
  ssPlayerX += (targetX - ssPlayerX) * 0.35;

  float yOff = 0, h = 60;
  if (ssAction == SS_JUMP) {
    float t = 1 - (ssActionTimer / SS_JUMP_FRAMES);
    yOff = -sin(t * PI) * 90;
  } else if (ssAction == SS_DUCK) {
    h = 34;
  }
  float py = ssGroundY + yOff;

  if (ssHoverTimer > 0) {
    noStroke();
    fill(120, 230, 255, 70);
    ellipse(ssPlayerX, py + 8, 80 + 6 * sin(frameCount * 0.4), 30);
  }
  fill(80, 200, 255);
  rectMode(CENTER);
  rect(ssPlayerX, py - (h - 60) / 2, 46, h, 10);
  fill(20, 40, 60);
  ellipse(ssPlayerX - 10, py - 10 - (h - 60) / 2, 8, 8);
  ellipse(ssPlayerX + 10, py - 10 - (h - 60) / 2, 8, 8);
  rectMode(CORNER);
}

void ssDrawObstacles() {
  for (SSObstacle o : ssObstacles) o.draw();
}

void ssDrawHud() {
  fill(255);
  textSize(18);
  textAlign(LEFT, TOP);
  text("Score: " + ssScore, 14, 12);
  textAlign(RIGHT, TOP);
  text("Best: " + ssBestScore(), ssVw - 14, 12);
  textAlign(CENTER, CENTER);
}

void ssOverlay(String title, String sub, String hint) {
  fill(0, 160);
  rect(0, 0, ssVw, ssVh);
  fill(255);
  textSize(28); text(title, ssVw/2, ssVh/2 - 50);
  textSize(16); text(sub,   ssVw/2, ssVh/2 + 4);
  fill(180);
  textSize(13); text(hint,  ssVw/2, ssVh/2 + 44);
}

// ============================================================
//  GAME LOGIC
// ============================================================
void ssUpdateGame() {
  if (ssAction != SS_RUN) {
    ssActionTimer--;
    if (ssActionTimer <= 0) ssAction = SS_RUN;
  }
  if (ssHoverTimer > 0) ssHoverTimer--;
  ssSpeed    = 6 + ssScore * 0.08;
  ssSpawnGap = max(28, 70 - ssScore * 0.6);

  ssSpawnTimer++;
  if (ssSpawnTimer >= ssSpawnGap) {
    ssSpawnTimer = 0;
    int lane = (random(1) < 0.5) ? 0 : 1;
    float r = random(1);
    int kind = (r < 0.5) ? SS_BLOCK : (r < 0.75 ? SS_HURDLE : SS_HIGHBAR);
    ssObstacles.add(new SSObstacle(lane, kind));
  }

  for (int i = ssObstacles.size() - 1; i >= 0; i--) {
    SSObstacle o = ssObstacles.get(i);
    o.y += ssSpeed;
    if (o.lane == ssPlayerLane && abs(o.y - ssGroundY) < 48) {
      boolean safe = false;
      if (ssHoverTimer > 0)                           safe = true;
      if (o.kind == SS_HURDLE  && ssAction == SS_JUMP) safe = true;
      if (o.kind == SS_HIGHBAR && ssAction == SS_DUCK) safe = true;
      if (!safe) { ssGameOver(); return; }
    }
    if (o.y > ssVh + 40) { ssObstacles.remove(i); ssScore++; }
  }
}

void ssGameOver() {
  ssSubmitScore(ssScore);
  ssState = SS_OVER;
}

void ssStartGame() {
  ssObstacles.clear();
  ssScore = 0; ssSpeed = 6; ssSpawnGap = 70; ssSpawnTimer = 0;
  ssPlayerLane = 0; ssAction = SS_RUN; ssActionTimer = 0;
  ssHoverTimer = 0;
  ssState = SS_PLAY;
}

// ============================================================
//  HIGH SCORES
// ============================================================
int ssBestScore() { return ssHighScores.size() > 0 ? ssHighScores.get(0) : 0; }

void ssSubmitScore(int s) {
  ssHighScores.append(s);
  ssHighScores.sortReverse();
  while (ssHighScores.size() > SS_MAX_SCORES) ssHighScores.remove(ssHighScores.size() - 1);
  ssSaveScores();
}

void ssLoadScores() {
  ssHighScores.clear();
  String[] lines = loadStrings(SS_SCORE_FILE);
  if (lines != null) {
    for (String ln : lines) {
      ln = ln.trim();
      if (ln.length() == 0) continue;
      try { ssHighScores.append(Integer.parseInt(ln)); } catch (Exception e) {}
    }
    ssHighScores.sortReverse();
  }
}

void ssSaveScores() {
  String[] out = new String[ssHighScores.size()];
  for (int i = 0; i < ssHighScores.size(); i++) out[i] = str(ssHighScores.get(i));
  saveStrings(dataPath(SS_SCORE_FILE), out);
}

// ============================================================
//  OBSTACLE CLASS
// ============================================================
class SSObstacle {
  int lane, kind;
  float x, y;
  SSObstacle(int lane, int kind) {
    this.lane = lane;
    this.kind = kind;
    this.x = (lane == 0) ? ssLaneLeftX : ssLaneRightX;
    this.y = -40;
  }
  void draw() {
    rectMode(CENTER);
    if (kind == SS_BLOCK) {
      fill(255, 90, 90);  rect(x, y, 50, 50, 8);
      fill(120, 20, 20);  rect(x, y, 30, 30, 4);
    } else if (kind == SS_HURDLE) {
      fill(240, 210, 70);  rect(x, y, 56, 22, 5);
    } else {
      fill(180, 110, 230); rect(x, y, 56, 22, 5);
    }
    rectMode(CORNER);
  }
}

void pad0SS(){

}

void pad1SS(){

}

void pad2SS(){

}

void pad3SS(){

}
