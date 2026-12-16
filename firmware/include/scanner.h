#pragma once

#include <Arduino.h>

class BarcodeScanner {
 public:
  void begin();
  // Passively listens on UART1 for GM65 Auto-Sensing reads (or manual trigger reads)
  bool pollBarcode(String& outCode, uint32_t nowMs);
  // Sends backup manual trigger command (~T.) to MH-ET LIVE V3.0 / GM65
  void triggerManualScan();

 private:
  bool finalizeBuffer(String& outCode, uint32_t nowMs);
  String buffer_;
  uint32_t lastByteMs_ = 0;
  String lastEmittedCode_;
  uint32_t lastEmitMs_ = 0;
};
