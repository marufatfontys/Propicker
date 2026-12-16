#include "scanner.h"

#include "config.h"

void BarcodeScanner::begin() {
  Serial1.begin(SCANNER_BAUD, SERIAL_8N1, SCANNER_RX, SCANNER_TX);
  buffer_.reserve(128);
  Serial.printf("[Scanner] UART1 listening at %lu baud (RX=%d, TX=%d)\n",
                static_cast<unsigned long>(SCANNER_BAUD), SCANNER_RX, SCANNER_TX);
}

void BarcodeScanner::triggerManualScan() {
  Serial1.print(SCANNER_TRIGGER);
  Serial1.flush();
  Serial.println("[Scanner] Sent backup manual trigger (~T.)");
}

bool BarcodeScanner::finalizeBuffer(String& outCode, uint32_t nowMs) {
  String candidate = buffer_;
  buffer_ = "";
  candidate.trim();
  if (candidate.isEmpty()) {
    return false;
  }

  // Cooldown suppresses accidental double-reads in GM65 Auto-Sensing mode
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
    char c = static_cast<char>(Serial1.read());
    if (c == '\r' || c == '\n') {
      if (!buffer_.isEmpty()) {
        return finalizeBuffer(outCode, nowMs);
      }
      continue;
    }

    // Preserve printable ASCII AND GS1 FNC1 Group Separator (0x1D)
    if ((c >= 0x20 && c <= 0x7E) || c == 0x1D) {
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
