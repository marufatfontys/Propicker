#pragma once

#include <Arduino.h>

enum class ScannerProtocol : uint8_t {
  Unknown = 0,
  MhEtV3,    // ASCII ~M... / ~T. protocol (MH-ET LIVE Scanner V3.0)
  GrowGm65,  // Binary 0x7E 0x00 ... protocol (Grow GM65/GM60)
};

class BarcodeScanner {
 public:
  void begin();
  // Passively listens on UART1 for Auto-Sensing reads (or manual trigger reads)
  bool pollBarcode(String& outCode, uint32_t nowMs);
  // Sends backup manual trigger command (~T. or GM65 binary trigger)
  void triggerManualScan();
  // Attempts UART auto-configuration (Induction Auto-Sensing + Data Matrix ON + Save)
  bool configureAutoSenseAndDataMatrix();

  ScannerProtocol detectedProtocol() const { return protocol_; }

 private:
  bool sendMhEtCmd(const char* cmd, uint32_t waitMs = 180);
  bool probeAndConfigureGm65();
  void drainInput(uint32_t quietMs = 60);
  bool finalizeBuffer(String& outCode, uint32_t nowMs);

  ScannerProtocol protocol_ = ScannerProtocol::Unknown;
  String buffer_;
  uint32_t lastByteMs_ = 0;
  String lastEmittedCode_;
  uint32_t lastEmitMs_ = 0;
};
