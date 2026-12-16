#pragma once

#include <Arduino.h>

class TouchCST816 {
 public:
  bool begin();
  // Returns true once per distinct tap with landscape (320x170) coordinates
  bool pollTap(int16_t& outX, int16_t& outY, uint32_t nowMs);

 private:
  bool readTouchPoint(uint8_t& fingerNum, uint16_t& rawX, uint16_t& rawY);
  bool initialized_ = false;
  bool wasPressed_ = false;
  uint32_t lastTapMs_ = 0;
  uint32_t lastPressSeenMs_ = 0;
};
