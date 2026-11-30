// BOOK READER - accessibility app, hands-free reading with head tilt + FSR.
// Self-contained: uses Player 1's sensor (sensors[0]) and the existing direction/FSR values only.
//   tilt RIGHT = next page      tilt LEFT = previous page   (one page per tilt, return to NEUTRAL to re-arm)
//   Copper Pad 2 = zoom in, Copper Pad 3 = zoom out (one step per touch)
//   hold squeeze 1.5 s = exit to menu (a short squeeze does nothing)
// The story is loaded from data/book.txt (one paragraph per line, first line = title).

final color PAPER     = #F6F0E0;
final color INK       = #1E1B16;
final color PAGE_GREY = #6B6455;

final int BOOK_NORMAL = 20;     // normal text size (px)
final int BOOK_LARGE  = 28;     // enlarged text size (px)
final int[] BOOK_SIZES = {16, 20, 24, 28, 32};   // zoom steps; 20 = normal (default), 28 = enlarged
final int BOOK_DEFAULT_IDX = 1;

// reading page geometry (logical 1400 x 800 canvas)
final int BOOK_X = 150, BOOK_Y = 96, BOOK_W = 1100, BOOK_H = 600;
final int BOOK_PAD_X = 80;      // left/right margin inside the page
final int BOOK_TOP = 50;        // top margin inside the page
final int BOOK_TEXT_H = 480;    // height available for text (page number sits below this)

PFont bookFont;
String[] bookParas;                      // paragraphs from book.txt; [0] is the title
StringList lineTxt = new StringList();   // wrapped lines ("" = gap between paragraphs)
IntList lineOff = new IntList();         // character offset in the story where each line starts
IntList pageStart = new IntList();       // index of the first line on each page

int bookPage = 0;
int bookSizeIdx = BOOK_DEFAULT_IDX;
int[] bookPadSeen = new int[4];  // pad touch counts already handled (see Sensor.padCount)
int bookAnchorOff = 0;           // story position (char offset) where the reader last turned a page;
                                 // zooming re-finds the page from this, so repeated zooms don't drift
boolean bookTiltLock = true;     // true until the head is back at NEUTRAL
boolean bookEntryLock = true;    // true until the FSR that opened the reader is released
boolean bookFsrDown = false;
int bookFsrStart = 0;

// ------------------------------------------------------------ setup / loading
void startBook() {
  if (bookFont == null) bookFont = createFont("Serif", 32, true);
  if (bookParas == null) bookLoad();
  bookPaginate();
  bookPage = constrain(bookPage, 0, pageStart.size() - 1);   // resume where the reader left off
  bookAnchorOff = bookPageOffset(bookPage);
  for (int k = 0; k < 4; k++) bookPadSeen[k] = sensors[0].padCount[k];   // ignore earlier touches
  bookTiltLock = true;       // head must be NEUTRAL before the first page turn
  bookEntryLock = true;      // FSR must be released before zoom/exit are read
  bookFsrDown = false;
  bookFsrStart = 0;
}

void bookLoad() {
  String[] raw = loadStrings("book.txt");
  StringList p = new StringList();
  if (raw != null) {
    for (int i = 0; i < raw.length; i++) {
      String ln = trim(raw[i]);
      if (ln.length() > 0) p.append(ln);
    }
  }
  if (p.size() == 0) {
    p.append("Book not found");
    p.append("Place book.txt inside the data folder of this sketch.");
  }
  bookParas = p.array();
}

// ------------------------------------------------------------ pagination
int bookSize()    { return BOOK_SIZES[bookSizeIdx]; }
int bookLeading() { return round(bookSize() * 1.55); }

// Word-wrap every paragraph to the text width, then cut the lines into pages.
void bookPaginate() {
  textFont(bookFont);
  textSize(bookSize());
  float tw = BOOK_W - 2 * BOOK_PAD_X;

  lineTxt.clear();
  lineOff.clear();
  int off = 0;
  for (int pi = 0; pi < bookParas.length; pi++) {
    String p = bookParas[pi];
    if (pi == 0) {
      lineTxt.append(p);                 // title: one line, drawn larger
      lineOff.append(off);
    } else {
      lineTxt.append("");                // blank line between paragraphs
      lineOff.append(off);
      String cur = "";
      int curOff = off;
      int pos = 0;
      while (pos <= p.length()) {
        int sp = p.indexOf(' ', pos);
        if (sp < 0) sp = p.length();
        String w = p.substring(pos, sp);
        if (cur.length() == 0) {
          cur = w;
          curOff = off + pos;
        } else if (textWidth(cur + " " + w) > tw) {
          lineTxt.append(cur);
          lineOff.append(curOff);
          cur = w;
          curOff = off + pos;
        } else {
          cur = cur + " " + w;
        }
        pos = sp + 1;
      }
      if (cur.length() > 0) {
        lineTxt.append(cur);
        lineOff.append(curOff);
      }
    }
    off += p.length() + 2;
  }

  int perPage = max(1, BOOK_TEXT_H / bookLeading());
  pageStart.clear();
  int n = lineTxt.size();
  int i = 0;
  while (i < n) {
    while (i < n && i > 0 && lineTxt.get(i).length() == 0) i++;   // no blank line at top of a page
    if (i >= n) break;
    pageStart.append(i);
    int used = 0;
    while (i < n) {
      int cost = (i == 0) ? 2 : 1;       // the title takes two lines of height
      if (used + cost > perPage) break;
      used += cost;
      i++;
    }
  }
  if (pageStart.size() == 0) pageStart.append(0);
}

int bookPageOffset(int p) {
  return lineOff.get(pageStart.get(p));
}

int bookPageForOffset(int off) {
  int found = 0;
  for (int p = 0; p < pageStart.size(); p++) {
    if (lineOff.get(pageStart.get(p)) <= off) found = p;
  }
  return found;
}

// step = +1 (zoom in) or -1 (zoom out); does nothing at the smallest / largest size
void bookZoom(int step) {
  int idx = constrain(bookSizeIdx + step, 0, BOOK_SIZES.length - 1);
  if (idx == bookSizeIdx) return;
  bookSizeIdx = idx;
  bookPaginate();
  bookPage = bookPageForOffset(bookAnchorOff);   // same place in the story, whatever the size
}

String bookSizeLabel() {
  int s = bookSize();
  return "TEXT SIZE: " + (s == BOOK_NORMAL ? "NORMAL " : s == BOOK_LARGE ? "LARGE " : "") + s;
}

// ------------------------------------------------------------ input
void bookControls() {
  Sensor s = sensors[0];

  // --- head tilt: exactly one page per tilt, NEUTRAL re-arms ---
  if (!s.calibrated) {
    bookTiltLock = true;
  } else {
    int d = s.currentDirection;
    if (d == NEUTRAL) {
      bookTiltLock = false;
    } else if (!bookTiltLock) {
      if (d == RIGHT) {
        bookPage = min(bookPage + 1, pageStart.size() - 1);
        bookAnchorOff = bookPageOffset(bookPage);
        bookTiltLock = true;
      } else if (d == LEFT) {
        bookPage = max(bookPage - 1, 0);
        bookAnchorOff = bookPageOffset(bookPage);
        bookTiltLock = true;
      }
    }
  }

  // --- Copper Pads: each touch event = one zoom step (the firmware reports a touch once, so a
  //     held pad does not repeat; it must be released and touched again) ---
  int p2 = s.padCount[2], p3 = s.padCount[3];
  int zin = p2 - bookPadSeen[2], zout = p3 - bookPadSeen[3];
  bookPadSeen[2] = p2;
  bookPadSeen[3] = p3;
  for (int k = 0; k < zin; k++) bookZoom(1);      // one step per touch event
  for (int k = 0; k < zout; k++) bookZoom(-1);

  // --- FSR: hold >= 1.5 s = exit. A short press does nothing. ---
  boolean pressed = s.fsr > 200;
  if (!pressed) {
    bookEntryLock = false;               // the press that opened the reader has been released
    bookFsrDown = false;
  } else if (!bookEntryLock) {
    if (!bookFsrDown) {
      bookFsrDown = true;
      bookFsrStart = millis();
    } else if (millis() - bookFsrStart >= EXIT_HOLD_MS) {
      game = 0;                          // long press: back to the menu (no zoom)
      fsrLock = true;                    // menu waits for release before selecting again
      fsrHeld = 0;
      bookFsrDown = false;
    }
  }
}

// ------------------------------------------------------------ drawing
void bookFrame() {
  bookControls();
  if (game == 4) drawBook();
}

// NOTE: direction.pde defines LEFT = 3 / RIGHT = 1, which shadow Processing's own LEFT / RIGHT
// (LEFT = 3 is actually Processing's CENTER). So pxText() and textAlign(LEFT, ...) center their text
// on x. Book Reader therefore uses PConstants.LEFT / RIGHT directly through this helper, which
// copies pxText's look (dark drop shadow + colour).
void bookLabel(String s, float x, float y, int sz, color c, int align) {
  textFont(pxFont);
  textSize(sz);
  textAlign(align, TOP);
  fill(0, 160);
  text(s, x + max(1, sz / 12), y + max(1, sz / 12));
  fill(c);
  text(s, x, y);
}

void drawBook() {
  kerbH(0, 0, W, 10);
  checker(0, H - 20, W, 20, 10, WHITE, BG);
  bookLabel("BOOK READER", 60, 34, 32, WHITE, PConstants.LEFT);
  bookLabel("HOLD SQUEEZE = EXIT", W - 60, 44, 16, GREY, PConstants.RIGHT);

  // exit progress bar (only shown once the press is clearly a hold)
  if (bookFsrDown && !bookEntryLock && millis() - bookFsrStart > 300) {
    fill(RED);
    noStroke();
    rect(60, 80, (W - 120) * constrain((millis() - bookFsrStart) / (float) EXIT_HOLD_MS, 0, 1), 6);
  }

  // page
  noStroke();
  fill(0, 150);
  rect(BOOK_X + 10, BOOK_Y + 10, BOOK_W, BOOK_H);
  fill(PAPER);
  rect(BOOK_X, BOOK_Y, BOOK_W, BOOK_H);
  fill(RED);
  rect(BOOK_X, BOOK_Y, BOOK_W, 6);

  // text
  int total = pageStart.size();
  int first = pageStart.get(bookPage);
  int last = (bookPage + 1 < total) ? pageStart.get(bookPage + 1) : lineTxt.size();
  int sz = bookSize();
  int lead = bookLeading();
  float y = BOOK_Y + BOOK_TOP;
  textFont(bookFont);
  for (int i = first; i < last; i++) {
    String t = lineTxt.get(i);
    if (i == 0) {
      textSize(round(sz * 1.5));
      textAlign(CENTER, TOP);
      fill(REDD);
      text(t, BOOK_X + BOOK_W / 2, y);
      y += lead * 2;
    } else {
      if (t.length() > 0) {
        textSize(sz);
        textAlign(PConstants.LEFT, TOP);
        fill(INK);
        text(t, BOOK_X + BOOK_PAD_X, y);
      }
      y += lead;
    }
  }

  // page indicator
  textFont(bookFont);
  textSize(18);
  textAlign(CENTER, TOP);
  fill(PAGE_GREY);
  text("Page " + (bookPage + 1) + " / " + total, BOOK_X + BOOK_W / 2, BOOK_Y + BOOK_H - 42);

  // text-size indicator + sensor note
  noStroke();
  fill(bookSize() > BOOK_NORMAL ? RED : PANEL2);
  rect(60, 712, 330, 30);
  bookLabel(bookSizeLabel(), 72, 719, 16, WHITE, PConstants.LEFT);
  Sensor s = sensors[0];
  if (!s.calibrated) bookLabel("CALIBRATING " + s.sampleCount + "/" + TOTAL_SAMPLES, W - 60, 719, 16, RED, PConstants.RIGHT);
  else bookLabel("P1 SENSOR", W - 60, 719, 16, GREY, PConstants.RIGHT);

  // controls
  bookLabel("TILT RIGHT = NEXT   TILT LEFT = BACK   PAD 2 = ZOOM +   PAD 3 = ZOOM -   HOLD SQUEEZE = EXIT", 60, 752, 16, GREY, PConstants.LEFT);
}
