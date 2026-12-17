#pragma once

#include <Arduino.h>

enum class TouchPhase : uint8_t {
  None = 0,
  Down,
  Move,
  Up,
};

struct TouchSample {
  TouchPhase phase = TouchPhase::None;
  int16_t x = 0;
  int16_t y = 0;
  int16_t startX = 0;
  int16_t startY = 0;
  int16_t dx = 0;
  int16_t dy = 0;
  int16_t totalDx = 0;
  int16_t totalDy = 0;
  bool isTap = false;
  bool isBackSwipe = false;
};

class TouchCST816 {
 public:
  bool begin();
  // Continuous 60+ Hz pointer tracking for 1:1 finger-following scroll, press highlights, taps & back-swipes
  bool poll(TouchSample& out, uint32_t nowMs);
  bool isTouching() const { return tracking_; }

 private:
  bool readTouchPoint(uint8_t& fingerNum, uint16_t& rawX, uint16_t& rawY);
  void mapToLandscape(uint16_t rawX, uint16_t rawY, int16_t& lx, int16_t& ly) const;
  bool emitRelease(TouchSample& out, uint32_t nowMs);

  bool initialized_ = false;
  bool tracking_ = false;
  bool movedBeyondTap_ = false;
  int16_t startX_ = 0;
  int16_t startY_ = 0;
  int16_t lastX_ = 0;
  int16_t lastY_ = 0;
  uint32_t lastTapMs_ = 0;
  uint32_t lastPressSeenMs_ = 0;
};
