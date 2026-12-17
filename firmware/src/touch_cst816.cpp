#include "touch_cst816.h"

#include <Wire.h>
#include <stdlib.h>

#include "config.h"

namespace {
volatile bool g_touchIrq = false;

constexpr int16_t TAP_SLOP_PX           = 14;   // Movement above this cancels a tap and starts drag
constexpr int16_t BACK_SWIPE_MIN_X      = 54;   // Horizontal swipe-right distance to go back
constexpr uint32_t RELEASE_TIMEOUT_MS   = 55;   // Snappy lift detection when CST816 stops pulsing INT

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

  Wire.beginTransmission(TOUCH_I2C_ADDR);
  uint8_t err = Wire.endTransmission();
  initialized_ = true;
  if (err == 0) {
    Serial.println("[Touch] CST816 detected at I2C 0x15 (continuous 1:1 smooth touch enabled)");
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

bool TouchCST816::emitRelease(TouchSample& out, uint32_t nowMs) {
  tracking_ = false;
  const int16_t totalDx = lastX_ - startX_;
  const int16_t totalDy = lastY_ - startY_;
  const int16_t adx = abs(totalDx);
  const int16_t ady = abs(totalDy);

  out.phase = TouchPhase::Up;
  out.x = lastX_;
  out.y = lastY_;
  out.startX = startX_;
  out.startY = startY_;
  out.dx = 0;
  out.dy = 0;
  out.totalDx = totalDx;
  out.totalDy = totalDy;
  out.isBackSwipe = (totalDx >= BACK_SWIPE_MIN_X && adx > (ady * 3) / 2);

  if (!movedBeyondTap_ && !out.isBackSwipe && (nowMs - lastTapMs_) >= TOUCH_DEBOUNCE_MS) {
    out.isTap = true;
    lastTapMs_ = nowMs;
  } else {
    out.isTap = false;
  }
  movedBeyondTap_ = false;
  return true;
}

bool TouchCST816::poll(TouchSample& out, uint32_t nowMs) {
  out = TouchSample{};
  if (!initialized_) return false;

  if (tracking_ && !g_touchIrq && (nowMs - lastPressSeenMs_) >= RELEASE_TIMEOUT_MS) {
    return emitRelease(out, nowMs);
  }

  if (!g_touchIrq) return false;
  g_touchIrq = false;

  uint8_t fingerNum = 0;
  uint16_t rawX = 0;
  uint16_t rawY = 0;
  if (!readTouchPoint(fingerNum, rawX, rawY)) {
    return false;
  }

  if (fingerNum == 0) {
    if (tracking_) return emitRelease(out, nowMs);
    return false;
  }

  int16_t lx = 0;
  int16_t ly = 0;
  mapToLandscape(rawX, rawY, lx, ly);
  lastPressSeenMs_ = nowMs;

  if (!tracking_) {
    tracking_ = true;
    movedBeyondTap_ = false;
    startX_ = lx;
    startY_ = ly;
    lastX_ = lx;
    lastY_ = ly;

    out.phase = TouchPhase::Down;
    out.x = lx;
    out.y = ly;
    out.startX = lx;
    out.startY = ly;
    return true;
  }

  const int16_t dx = lx - lastX_;
  const int16_t dy = ly - lastY_;
  lastX_ = lx;
  lastY_ = ly;

  const int16_t totalDx = lx - startX_;
  const int16_t totalDy = ly - startY_;
  if (abs(totalDx) >= TAP_SLOP_PX || abs(totalDy) >= TAP_SLOP_PX) {
    movedBeyondTap_ = true;
  }

  out.phase = TouchPhase::Move;
  out.x = lx;
  out.y = ly;
  out.startX = startX_;
  out.startY = startY_;
  out.dx = dx;
  out.dy = dy;
  out.totalDx = totalDx;
  out.totalDy = totalDy;
  return true;
}
