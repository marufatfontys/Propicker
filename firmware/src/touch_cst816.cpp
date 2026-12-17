#include "touch_cst816.h"

#include <Wire.h>
#include <stdlib.h>

#include "config.h"

namespace {
volatile bool g_touchIrq = false;

constexpr int16_t DRAG_STEP_PX         = 24;   // Vertical drag pixels per live scroll step
constexpr int16_t SWIPE_Y_THRESHOLD_PX = 20;   // Quick vertical flick threshold on release
constexpr int16_t SWIPE_X_THRESHOLD_PX = 48;   // Horizontal back-swipe threshold on release
constexpr uint32_t RELEASE_TIMEOUT_MS  = 80;   // Consider finger lifted if no INT for 80 ms
constexpr uint32_t SCROLL_COOLDOWN_MS  = 85;   // Smooth pace for continuous drag-scrolling

void IRAM_ATTR onTouchInterrupt() {
  g_touchIrq = true;
}
}  // namespace

bool TouchCST816::begin() {
  pinMode(TOUCH_RST, OUTPUT);
  digitalWrite(TOUCH_RST, LOW);
  delay(10);
  digitalWrite(TOUCH_RST, HIGH);
  delay(50);

  Wire.begin(TOUCH_SDA, TOUCH_SCL);
  Wire.setClock(400000);

  pinMode(TOUCH_INT, INPUT_PULLUP);
  attachInterrupt(digitalPinToInterrupt(TOUCH_INT), onTouchInterrupt, FALLING);

  // Probe CST816 on I2C 0x15 (note: CST816 may sleep until touched, so non-fatal if NACK)
  Wire.beginTransmission(TOUCH_I2C_ADDR);
  uint8_t err = Wire.endTransmission();
  initialized_ = true;
  if (err == 0) {
    Serial.println("[Touch] CST816 detected at I2C 0x15 (tap + swipe/scroll enabled)");
  } else {
    Serial.println("[Touch] CST816 initialized (waiting for first touch interrupt)");
  }
  return initialized_;
}

bool TouchCST816::readTouchPoint(uint8_t& fingerNum, uint16_t& rawX, uint16_t& rawY) {
  Wire.beginTransmission(TOUCH_I2C_ADDR);
  Wire.write(0x01);  // Gesture ID .. Y_Low (0x01..0x06)
  if (Wire.endTransmission(false) != 0) {
    return false;
  }

  uint8_t received = Wire.requestFrom(static_cast<uint8_t>(TOUCH_I2C_ADDR), static_cast<uint8_t>(6));
  if (received < 6) {
    return false;
  }

  uint8_t buf[6];
  for (uint8_t i = 0; i < 6; ++i) {
    buf[i] = Wire.read();
  }

  fingerNum = buf[1];
  rawX = static_cast<uint16_t>(((buf[2] & 0x0F) << 8) | buf[3]);
  rawY = static_cast<uint16_t>(((buf[4] & 0x0F) << 8) | buf[5]);
  return true;
}

void TouchCST816::mapToLandscape(uint16_t rawX, uint16_t rawY, int16_t& lx, int16_t& ly) const {
  // Map portrait CST816 coordinates (170x320) to landscape rotation = 1 (320x170)
  lx = static_cast<int16_t>(rawY);
  ly = static_cast<int16_t>(LCD_WIDTH_RAW - static_cast<int16_t>(rawX));

#if TOUCH_INVERT_X
  lx = (SCREEN_W - 1) - lx;
#endif
#if TOUCH_INVERT_Y
  ly = (SCREEN_H - 1) - ly;
#endif

  lx = constrain(lx, static_cast<int16_t>(0), static_cast<int16_t>(SCREEN_W - 1));
  ly = constrain(ly, static_cast<int16_t>(0), static_cast<int16_t>(SCREEN_H - 1));
}

bool TouchCST816::finalizeGesture(TouchEvent& out, uint32_t nowMs) {
  tracking_ = false;
  if (dragScrolled_) {
    dragScrolled_ = false;
    return false;
  }

  const int16_t dx = lastX_ - startX_;
  const int16_t dy = lastY_ - startY_;
  const int16_t adx = abs(dx);
  const int16_t ady = abs(dy);

  if (ady >= SWIPE_Y_THRESHOLD_PX && ady >= adx) {
    out.type = (dy < 0) ? TouchEventType::SwipeUp : TouchEventType::SwipeDown;
    out.x = lastX_;
    out.y = lastY_;
    lastScrollMs_ = nowMs;
    return true;
  }

  if (adx >= SWIPE_X_THRESHOLD_PX && adx > (ady * 3) / 2) {
    out.type = (dx > 0) ? TouchEventType::SwipeRight : TouchEventType::SwipeLeft;
    out.x = lastX_;
    out.y = lastY_;
    lastTapMs_ = nowMs;
    return true;
  }

  if ((nowMs - lastTapMs_) < TOUCH_DEBOUNCE_MS) {
    return false;
  }
  lastTapMs_ = nowMs;
  out.type = TouchEventType::Tap;
  out.x = startX_;
  out.y = startY_;
  return true;
}

bool TouchCST816::pollEvent(TouchEvent& out, uint32_t nowMs) {
  out = TouchEvent{};
  if (!initialized_) {
    return false;
  }

  // If finger was tracking and CST816 stopped firing interrupts, finalize as lift
  if (tracking_ && !g_touchIrq && (nowMs - lastPressSeenMs_) >= RELEASE_TIMEOUT_MS) {
    return finalizeGesture(out, nowMs);
  }

  if (!g_touchIrq) {
    return false;
  }
  g_touchIrq = false;

  uint8_t fingerNum = 0;
  uint16_t rawX = 0;
  uint16_t rawY = 0;
  if (!readTouchPoint(fingerNum, rawX, rawY)) {
    return false;
  }

  if (fingerNum == 0) {
    if (tracking_) {
      return finalizeGesture(out, nowMs);
    }
    return false;
  }

  int16_t lx = 0;
  int16_t ly = 0;
  mapToLandscape(rawX, rawY, lx, ly);
  lastPressSeenMs_ = nowMs;

  if (!tracking_) {
    tracking_ = true;
    dragScrolled_ = false;
    startX_ = lx;
    startY_ = ly;
    anchorY_ = ly;
    lastX_ = lx;
    lastY_ = ly;
    return false;
  }

  lastX_ = lx;
  lastY_ = ly;

  // Live drag-to-scroll: step immediately as finger moves vertically across the screen
  const int16_t stepDy = ly - anchorY_;
  const int16_t totalDx = abs(lx - startX_);
  if (abs(stepDy) >= DRAG_STEP_PX && abs(ly - startY_) >= totalDx &&
      (nowMs - lastScrollMs_) >= SCROLL_COOLDOWN_MS) {
    anchorY_ = ly;
    dragScrolled_ = true;
    lastScrollMs_ = nowMs;
    out.type = (stepDy < 0) ? TouchEventType::SwipeUp : TouchEventType::SwipeDown;
    out.x = lx;
    out.y = ly;
    return true;
  }

  return false;
}
