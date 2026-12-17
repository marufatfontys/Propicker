#pragma once

#include <Arduino.h>

enum class TouchEventType : uint8_t {
  None = 0,
  Tap,
  SwipeUp,
  SwipeDown,
  SwipeLeft,
  SwipeRight,
};

struct TouchEvent {
  TouchEventType type = TouchEventType::None;
  int16_t x = 0;
  int16_t y = 0;
};

class TouchCST816 {
 public:
  bool begin();
  // Polls taps, real-time vertical drag-scrolls, and horizontal back-swipes in landscape (320x170)
  bool pollEvent(TouchEvent& out, uint32_t nowMs);

 private:
  bool readTouchPoint(uint8_t& fingerNum, uint16_t& rawX, uint16_t& rawY);
  void mapToLandscape(uint16_t rawX, uint16_t rawY, int16_t& lx, int16_t& ly) const;
  bool finalizeGesture(TouchEvent& out, uint32_t nowMs);

  bool initialized_ = false;
  bool tracking_ = false;
  bool dragScrolled_ = false;
  int16_t startX_ = 0;
  int16_t startY_ = 0;
  int16_t anchorY_ = 0;
  int16_t lastX_ = 0;
  int16_t lastY_ = 0;
  uint32_t lastTapMs_ = 0;
  uint32_t lastScrollMs_ = 0;
  uint32_t lastPressSeenMs_ = 0;
};
