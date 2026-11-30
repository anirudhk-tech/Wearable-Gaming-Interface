import processing.serial.*;

String PORT_NAME_1 = "/dev/ttyACM0";
String PORT_NAME_2 = "/dev/ttyACM1";
int baudrate = 115200;
Serial port1, port2;
// spectra, fsr, x, y, z, c0, c1, c2, c3
String[] values = new String[10]; // 9 -> 5 are fixed and 4 are variables
// player 1
float spectra, fsr, c, x, y, z;
float sumSpectra, baseSpectra;

// player 2
float spectra_2, fsr_2, c_2, x_2, y_2, z_2;
float sumSpectra_2, baseSpectra_2;

void setupSerial() {
  StringList ports = new StringList(Serial.list());
  printArray(ports);

  if (ports.hasValue(PORT_NAME_1)) {
    port1 = new Serial(this, PORT_NAME_1, baudrate);
    port1.bufferUntil('\n');
  }

  if (ports.hasValue(PORT_NAME_2)) {
    port2 = new Serial(this, PORT_NAME_2, baudrate);
    port2.bufferUntil('\n');
  }
}

void serialEvent(Serial p) {
  String line = p.readStringUntil('\n');
  if (line == null) return;
  line = trim(line);
  //println("serial: " + line);

  values = splitTokens(line, ",");
  if (values == null || values.length < 5) return;
  
  //println("values.length: " + values.length);
  
  if (p == port1){ // Player 1
    println("P1: " + line);
  
    spectra = float(values[0]);
    fsr = float(values[1]);
    //println("fsr: " + fsr);
    
    x = float(values[2]);
    y = float(values[3]);
    z = float(values[4]);
    
    if (!calibrated) {
      sumSpectra += spectra;
      sumY += y;
      sumZ += z;
      sampleCount++;
  
      if (sampleCount >= TOTAL_SAMPLES) {
        baseSpectra = sumSpectra / TOTAL_SAMPLES;
        baseY = sumY / TOTAL_SAMPLES;
        baseZ = sumZ / TOTAL_SAMPLES;
        calibrated = true;
        currentDirection = NEUTRAL;
      }
    } else {
      diffY = y - baseY;
      diffZ = z - baseZ;
      currentDirection = detectDirection(diffY, diffZ);
    }
    
    if(values.length == 6){
      c = float(values[5]);
      
      println("active W: " + activeWindow + "c: " + c);
      
      if (c == 0){
        if(activeWindow == 1) pad0BB();
        if(activeWindow == 2) pad0P();
        if(activeWindow == 3) pad0R();
        if(activeWindow == 4) pad0SS();
      }
      if (c == 1){
        if(activeWindow == 1) pad1BB();
        if(activeWindow == 2) pad1P();
        if(activeWindow == 3) pad1R();
        if(activeWindow == 4) pad1SS();
      }
      if (c == 2){
        if(activeWindow == 1) pad2BB();
        if(activeWindow == 2) pad2P();
        if(activeWindow == 3) pad2R();
        if(activeWindow == 4) pad2SS();
      }
      if (c == 3){
        if(activeWindow == 1) pad3BB();
        if(activeWindow == 2) pad3P();
        if(activeWindow == 3) pad3R();
        if(activeWindow == 4) pad3SS();
      }
    }
    
  }
  else if (p == port2){ // Player 2
    println("P2: " + line);
    
    spectra_2 = float(values[0]);
    fsr_2 = float(values[1]);
    //println("fsr: " + fsr);
    
    x_2 = float(values[2]);
    y_2 = float(values[3]);
    z_2 = float(values[4]);
    
    if (!calibrated_2) {
      sumSpectra_2 += spectra_2;
      sumY_2 += y_2;
      sumZ_2 += z_2;
      sampleCount_2++;
  
      if (sampleCount_2 >= TOTAL_SAMPLES) {
        baseSpectra_2 = sumSpectra_2 / TOTAL_SAMPLES;
        baseY_2 = sumY_2 / TOTAL_SAMPLES;
        baseZ_2 = sumZ_2 / TOTAL_SAMPLES;
        calibrated_2 = true;
        currentDirection_2 = NEUTRAL;
      }
    } else {
      diffY_2 = y_2 - baseY_2;
      diffZ_2 = z_2 - baseZ_2;
      currentDirection_2 = detectDirection(diffY_2, diffZ_2);
    }
    
  
}
  
}
