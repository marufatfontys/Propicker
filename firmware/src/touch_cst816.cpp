#include "touch_cst816.h"

#include <Wire.h>

#include "config.h"

namespace {
volatile bool g_touchIrq = false;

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
    Serial.println("[Touch] CST816 detected at I2C 0x15");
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

bool TouchCST816::pollTap(int16_t& outX, int16_t& outY, uint32_t nowMs) {
  if (!initialized_) {
    return false;
  }

  // Release press latch automatically if finger lifted and no IRQ arrived recently
  if (wasPressed_ && !g_touchIrq && (nowMs - lastPressSeenMs_) > 120) {
    wasPressed_ = false;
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
    wasPressed_ = false;
    return false;
  }

  lastPressSeenMs_ = nowMs;
  if (wasPressed_) {
    return false;  // Finger still held down
  }
  wasPressed_ = true;

  if ((nowMs - lastTapMs_) < TOUCH_DEBOUNCE_MS) {
    return false;
  }
  lastTapMs_ = nowMs;

  // Map portrait CST816 coordinates (170x320) to landscape rotation = 1 (320x170)
  int16_t lx = static_cast<int16_t>(rawY);
  int16_t ly = static_cast<int16_t>(LCD_WIDTH_RAW - static_cast<int16_t>(rawX));

#if TOUCH_INVERT_X
  lx = (SCREEN_W - 1) - lx;
#endif
#if TOUCH_INVERT_Y
  ly = (SCREEN_H - 1) - ly;
#endif

  outX = constrain(lx, static_cast<int16_t>(0), static_cast<int16_t>(SCREEN_W - 1));
  outY = constrain(ly, static_cast<int16_t>(0), static_cast<int16_t>(SCREEN_H - 1));
  return true;
}
