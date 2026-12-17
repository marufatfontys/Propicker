#include "scanner.h"

#include "config.h"

namespace {

bool isProtocolControlReply(const String& s) {
  if (s.isEmpty()) return true;
  if (s == "T" || s == "ACK" || s == "NAK" || s == "ENQ") return true;
  if (s == "[ACK]" || s == "[NAK]" || s == "[ENQ]" || s == "T[ACK]" || s == "T[NAK]") return true;
  if (s.startsWith("~M") || s.startsWith("~T")) return true;
  return false;
}

}  // namespace

void BarcodeScanner::begin() {
  Serial1.begin(SCANNER_BAUD, SERIAL_8N1, SCANNER_RX, SCANNER_TX);
  buffer_.reserve(160);
  Serial.printf("[Scanner] UART1 listening at %lu baud (RX=%d, TX=%d)\n",
                static_cast<unsigned long>(SCANNER_BAUD), SCANNER_RX, SCANNER_TX);

  // Give the scanner module time to finish its power-on boot before UART config
  delay(450);
  configureAutoSenseAndDataMatrix();
}

void BarcodeScanner::drainInput(uint32_t quietMs) {
  uint32_t start = millis();
  uint32_t lastRx = start;
  while ((millis() - lastRx) < quietMs && (millis() - start) < 500) {
    while (Serial1.available() > 0) {
      Serial1.read();
      lastRx = millis();
    }
    delay(5);
  }
}

bool BarcodeScanner::sendMhEtCmd(const char* cmd, uint32_t waitMs) {
  drainInput(20);
  Serial1.print(cmd);
  Serial1.flush();

  uint32_t start = millis();
  bool gotAck = false;
  String reply;
  while ((millis() - start) < waitMs) {
    while (Serial1.available() > 0) {
      uint8_t b = static_cast<uint8_t>(Serial1.read());
      if (b == 0x06) {
        gotAck = true;
      } else if (b >= 0x20 && b <= 0x7E) {
        reply += static_cast<char>(b);
      }
    }
    if (gotAck || reply.indexOf("ACK") >= 0) {
      gotAck = true;
      delay(25);
      drainInput(20);
      break;
    }
    delay(5);
  }
  Serial.printf("[Scanner] MH-ET cmd %s -> %s%s\n",
                cmd, gotAck ? "ACK" : "no-ack",
                reply.isEmpty() ? "" : (" (" + reply + ")").c_str());
  return gotAck;
}

bool BarcodeScanner::probeAndConfigureGm65() {
  drainInput(20);
  // Read register 0x0000 (Operating Mode + Lights + Beep)
  const uint8_t readMode[] = {0x7E, 0x00, 0x07, 0x01, 0x00, 0x00, 0x01, 0xAB, 0xCD};
  Serial1.write(readMode, sizeof(readMode));
  Serial1.flush();

  uint8_t resp[16] = {0};
  size_t len = 0;
  uint32_t start = millis();
  while ((millis() - start) < 220 && len < sizeof(resp)) {
    while (Serial1.available() > 0 && len < sizeof(resp)) {
      resp[len++] = static_cast<uint8_t>(Serial1.read());
    }
    if (len >= 7) break;
    delay(5);
  }

  // GM65 read response header: 0x02 0x00 0x00 0x01 <value> <crcLo> <crcHi>
  if (len < 5 || resp[0] != 0x02 || resp[1] != 0x00 || resp[2] != 0x00 || resp[3] != 0x01) {
    return false;
  }

  protocol_ = ScannerProtocol::GrowGm65;
  const uint8_t curMode = resp[4];
  // Preserve bits 7..2 (LED, beep, illumination, aimer) and set bits 1..0 = 11 (Induction/Auto-Sense)
  const uint8_t senseMode = static_cast<uint8_t>((curMode & 0xFC) | 0x03);
  Serial.printf("[Scanner] Grow GM65 detected (reg 0x0000=0x%02X -> 0x%02X Auto-Sense)\n",
                curMode, senseMode);

  const uint8_t writeMode[] = {0x7E, 0x00, 0x08, 0x01, 0x00, 0x00, senseMode, 0xAB, 0xCD};
  Serial1.write(writeMode, sizeof(writeMode));
  Serial1.flush();
  delay(120);
  drainInput(30);

  // Enable Data Matrix decoding: register 0x0054 bit 0 = 1
  const uint8_t enableDm[] = {0x7E, 0x00, 0x08, 0x01, 0x00, 0x54, 0x01, 0xAB, 0xCD};
  Serial1.write(enableDm, sizeof(enableDm));
  Serial1.flush();
  delay(120);
  drainInput(30);

  // Save GM65 settings to EEPROM
  const uint8_t saveEeprom[] = {0x7E, 0x00, 0x09, 0x01, 0x00, 0x00, 0xDE, 0xC8};
  Serial1.write(saveEeprom, sizeof(saveEeprom));
  Serial1.flush();
  delay(180);
  drainInput(40);
  Serial.println("[Scanner] Grow GM65 configured: Auto-Sensing + DataMatrix ON + Saved");
  return true;
}

bool BarcodeScanner::configureAutoSenseAndDataMatrix() {
  // 1. Try MH-ET LIVE V3.0 ASCII configuration protocol (~Mxxxxyyyy.)
  if (sendMhEtCmd("~M00910001.", 200)) {
    protocol_ = ScannerProtocol::MhEtV3;
    sendMhEtCmd("~M00210002.", 200);  // Induction / Auto-Sensing Mode
    sendMhEtCmd("~M01710001.", 200);  // Data Matrix 2D Decoding ON
    sendMhEtCmd("~MA5F0506A.", 250);  // Save User Defaults to Flash
    sendMhEtCmd("~M00910000.", 180);  // Exit Setup Mode
    drainInput(40);
    Serial.println("[Scanner] MH-ET LIVE V3.0 configured: Auto-Sensing + DataMatrix ON + Saved");
    return true;
  }

  // 2. Fallback probe for Grow GM65 binary register protocol (0x7E 0x00 ...)
  if (probeAndConfigureGm65()) {
    return true;
  }

  drainInput(40);
  Serial.println("[Scanner] No UART ACK during auto-config (check S-RX->GPIO43 wiring or scan Setup QRs on /labels.html)");
  return false;
}

void BarcodeScanner::triggerManualScan() {
  if (protocol_ == ScannerProtocol::GrowGm65) {
    const uint8_t triggerCmd[] = {0x7E, 0x00, 0x08, 0x01, 0x00, 0x02, 0x01, 0xAB, 0xCD};
    Serial1.write(triggerCmd, sizeof(triggerCmd));
    Serial1.flush();
    Serial.println("[Scanner] Sent GM65 binary trigger");
  } else {
    Serial1.print(SCANNER_TRIGGER);
    Serial1.flush();
    Serial.println("[Scanner] Sent backup manual trigger (~T.)");
  }
}

bool BarcodeScanner::finalizeBuffer(String& outCode, uint32_t nowMs) {
  String candidate = buffer_;
  buffer_ = "";
  candidate.trim();
  if (isProtocolControlReply(candidate)) {
    return false;
  }

  // Cooldown suppresses accidental double-reads in Auto-Sensing mode
  if (candidate == lastEmittedCode_ &&
      (nowMs - lastEmitMs_) < SCAN_DUPLICATE_COOLDOWN_MS) {
    Serial.printf("[Scanner] Ignored duplicate scan within cooldown: %s\n", candidate.c_str());
    return false;
  }

  lastEmittedCode_ = candidate;
  lastEmitMs_ = nowMs;
  outCode = candidate;
  return true;
}

bool BarcodeScanner::pollBarcode(String& outCode, uint32_t nowMs) {
  while (Serial1.available() > 0) {
    uint8_t raw = static_cast<uint8_t>(Serial1.read());
    // Ignore control ACK/NAK/ENQ bytes returned by UART commands
    if (raw == 0x06 || raw == 0x15 || raw == 0x05) {
      continue;
    }

    char c = static_cast<char>(raw);
    if (c == '\r' || c == '\n') {
      if (!buffer_.isEmpty()) {
        return finalizeBuffer(outCode, nowMs);
      }
      continue;
    }

    // Preserve printable ASCII AND GS1 FNC1 Group Separator (0x1D)
    if ((raw >= 0x20 && raw <= 0x7E) || raw == 0x1D) {
      if (buffer_.length() < 160) {
        buffer_ += c;
      }
      lastByteMs_ = nowMs;
    }
  }

  if (!buffer_.isEmpty() && (nowMs - lastByteMs_) >= SCAN_FRAME_IDLE_MS) {
    return finalizeBuffer(outCode, nowMs);
  }

  return false;
}
