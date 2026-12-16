#include "display_ui.h"

#include "config.h"

namespace {
struct Rect {
  int16_t x;
  int16_t y;
  int16_t w;
  int16_t h;

  bool contains(int16_t px, int16_t py) const {
    return px >= x && px < (x + w) && py >= y && py < (y + h);
  }
};

constexpr Rect RECT_BL_BADGE = {238, 2, 78, 24};
constexpr Rect RECT_BTN_SCAN  = {6, 132, 98, 34};
constexpr Rect RECT_BTN_NEXT  = {111, 132, 98, 34};
constexpr Rect RECT_BTN_EMPTY = {216, 132, 98, 34};
}  // namespace

bool DisplayUI::begin(uint32_t nowMs) {
  // Configure PWM backlight (ESP32 Arduino Core 3.x native ledcAttach/ledcWrite with 2.x fallback)
#if defined(ESP_ARDUINO_VERSION_MAJOR) && (ESP_ARDUINO_VERSION_MAJOR >= 3)
  ledcAttach(PIN_LCD_BL, BL_PWM_FREQ, BL_PWM_RES);
#else
  ledcSetup(BL_PWM_LEGACY_CHANNEL, BL_PWM_FREQ, BL_PWM_RES);
  ledcAttachPin(PIN_LCD_BL, BL_PWM_LEGACY_CHANNEL);
#endif

  bus_ = new Arduino_ESP32LCD8(
      LCD_DC, LCD_CS, LCD_WR, LCD_RD,
      LCD_D0, LCD_D1, LCD_D2, LCD_D3,
      LCD_D4, LCD_D5, LCD_D6, LCD_D7);

  gfx_ = new Arduino_ST7789(
      bus_,
      LCD_RST,
      LCD_ROTATION,
      true,  // IPS panel
      LCD_WIDTH_RAW,
      LCD_HEIGHT_RAW,
      LCD_COL_OFFSET1,
      LCD_ROW_OFFSET1,
      LCD_COL_OFFSET2,
      LCD_ROW_OFFSET2);

  if (!gfx_->begin()) {
    Serial.println("[Display] Arduino_GFX begin() failed!");
    return false;
  }

  lastActivityMs_ = nowMs;
  dimmed_ = false;
  applyBacklightPercent(BL_PRESETS[brightnessIdx_]);
  gfx_->fillScreen(UiColors::BG);
  Serial.println("[Display] ST7789 320x170 landscape UI initialized");
  return true;
}

void DisplayUI::applyBacklightPercent(uint8_t percent) {
  uint8_t clamped = percent > 100 ? 100 : percent;
  uint8_t duty = static_cast<uint8_t>((static_cast<uint16_t>(clamped) * 255U) / 100U);
#if defined(ESP_ARDUINO_VERSION_MAJOR) && (ESP_ARDUINO_VERSION_MAJOR >= 3)
  ledcWrite(PIN_LCD_BL, duty);
#else
  ledcWrite(BL_PWM_LEGACY_CHANNEL, duty);
#endif
}

uint8_t DisplayUI::activeBrightnessPercent() const {
  return dimmed_ ? BL_IDLE_DIM_PERCENT : BL_PRESETS[brightnessIdx_];
}

void DisplayUI::updateIdleDim(uint32_t nowMs) {
  if (!dimmed_ && (nowMs - lastActivityMs_) >= IDLE_DIM_TIMEOUT_MS) {
    dimmed_ = true;
    applyBacklightPercent(BL_IDLE_DIM_PERCENT);
    Serial.println("[Display] Idle timeout — auto-dimmed backlight");
  }
}

bool DisplayUI::markActivityAndWake(uint32_t nowMs) {
  lastActivityMs_ = nowMs;
  if (dimmed_) {
    dimmed_ = false;
    applyBacklightPercent(BL_PRESETS[brightnessIdx_]);
    return true;  // Caller can swallow first touch so dimmed taps don't trigger buttons
  }
  return false;
}

void DisplayUI::cycleBrightness(uint32_t nowMs) {
  lastActivityMs_ = nowMs;
  dimmed_ = false;
  brightnessIdx_ = (brightnessIdx_ + 1) % BL_PRESET_COUNT;
  applyBacklightPercent(BL_PRESETS[brightnessIdx_]);
}

UiAction DisplayUI::hitTest(int16_t x, int16_t y) const {
  if (RECT_BL_BADGE.contains(x, y))  return UiAction::Brightness;
  if (RECT_BTN_SCAN.contains(x, y))  return UiAction::Scan;
  if (RECT_BTN_NEXT.contains(x, y))  return UiAction::Next;
  if (RECT_BTN_EMPTY.contains(x, y)) return UiAction::Empty;
  return UiAction::None;
}

String DisplayUI::truncateText(const String& text, size_t maxChars) const {
  if (text.length() <= maxChars) {
    return text;
  }
  if (maxChars <= 3) {
    return text.substring(0, maxChars);
  }
  return text.substring(0, maxChars - 2) + "..";
}

void DisplayUI::render(const AppState& state, uint32_t nowMs) {
  if (!gfx_) {
    return;
  }

  gfx_->fillScreen(UiColors::BG);

  // --------------------------------------------------------------------------
  // 1. Header Bar (y: 0..28)
  // --------------------------------------------------------------------------
  gfx_->fillRect(0, 0, SCREEN_W, 28, UiColors::CARD);
  gfx_->drawFastHLine(0, 28, SCREEN_W, UiColors::BORDER);

  const bool synced = state.isSynced(nowMs);
  String syncLabel = synced ? "SYNCED" : ("OFFLINE(" + String(state.unsyncedEvents) + ")");
  uint16_t syncColor = synced ? UiColors::GREEN
                              : (state.unsyncedEvents > 0 ? UiColors::RED : UiColors::AMBER);

  gfx_->fillRoundRect(6, 4, 114, 20, 4, syncColor);
  gfx_->setTextColor(UiColors::BG);
  gfx_->setTextSize(1);
  gfx_->setCursor(13, 10);
  gfx_->print(syncLabel);

  // Task Counter in header center
  String counterText;
  if (state.tasks.empty()) {
    counterText = "0/0";
  } else {
    counterText = String(state.currentIndex + 1) + "/" + String(state.tasks.size());
  }
  gfx_->setTextColor(UiColors::MUTED);
  gfx_->setTextSize(2);
  gfx_->setCursor(142, 7);
  gfx_->print(counterText);

  // Top-right Brightness Badge (tappable to cycle)
  gfx_->fillRoundRect(RECT_BL_BADGE.x, RECT_BL_BADGE.y + 2, RECT_BL_BADGE.w, 20, 4, UiColors::BORDER);
  gfx_->setTextColor(UiColors::CYAN);
  gfx_->setTextSize(1);
  gfx_->setCursor(RECT_BL_BADGE.x + 8, 10);
  gfx_->printf("BL:%3u%%", activeBrightnessPercent());

  // --------------------------------------------------------------------------
  // 2. Center Active Task Card (y: 33..126)
  // --------------------------------------------------------------------------
  gfx_->fillRoundRect(6, 33, SCREEN_W - 12, 93, 6, UiColors::CARD);
  gfx_->drawRoundRect(6, 33, SCREEN_W - 12, 93, 6, UiColors::BORDER);

  const PickTask* task = state.currentTask();
  if (!task) {
    gfx_->setTextColor(UiColors::CYAN);
    gfx_->setTextSize(2);
    gfx_->setCursor(26, 60);
    gfx_->print("NO ACTIVE WAVE");
    gfx_->setTextColor(UiColors::MUTED);
    gfx_->setTextSize(1);
    gfx_->setCursor(26, 86);
    gfx_->print("Push tasks from Supervisor App (192.168.4.1)");
  } else {
    // Bin Title (large, glanceable)
    gfx_->setTextColor(UiColors::CYAN);
    gfx_->setTextSize(3);
    gfx_->setCursor(14, 41);
    gfx_->print(truncateText(task->bin, 10));

    // Task status badge (top-right inside card)
    uint16_t statusColor = UiColors::BORDER;
    uint16_t statusTextColor = UiColors::TEXT;
    if (task->status == "DONE") {
      statusColor = UiColors::GREEN;
      statusTextColor = UiColors::BG;
    } else if (task->status == "EMPTY") {
      statusColor = UiColors::AMBER;
      statusTextColor = UiColors::BG;
    }
    gfx_->fillRoundRect(236, 40, 70, 20, 4, statusColor);
    gfx_->setTextColor(statusTextColor);
    gfx_->setTextSize(1);
    gfx_->setCursor(245, 46);
    gfx_->print(truncateText(task->status, 8));

    // Item Name
    gfx_->setTextColor(UiColors::TEXT);
    gfx_->setTextSize(2);
    gfx_->setCursor(14, 71);
    gfx_->print(truncateText(task->item, 24));

    // Barcode + Qty row
    gfx_->setTextColor(UiColors::MUTED);
    gfx_->setTextSize(1);
    gfx_->setCursor(14, 96);
    gfx_->print("CODE: " + truncateText(task->barcode, 20));

    String qtyText = "QTY " + String(task->qtyPicked) + "/" + String(task->qtyReq);
    gfx_->setTextColor(UiColors::TEXT);
    gfx_->setTextSize(2);
    gfx_->setCursor(210, 92);
    gfx_->print(qtyText);

    // Progress bar inside card bottom
    const int16_t barX = 14;
    const int16_t barY = 113;
    const int16_t barW = 292;
    const int16_t barH = 7;
    gfx_->fillRoundRect(barX, barY, barW, barH, 3, UiColors::BG);
    if (task->qtyReq > 0 && task->qtyPicked > 0) {
      int16_t fillW = static_cast<int16_t>((static_cast<int32_t>(barW) * task->qtyPicked) / task->qtyReq);
      if (fillW > barW) fillW = barW;
      uint16_t barColor = (task->status == "DONE") ? UiColors::GREEN : UiColors::CYAN;
      gfx_->fillRoundRect(barX, barY, fillW, barH, 3, barColor);
    }
  }

  // Optional Scan / Action Feedback Overlay Banner
  if (state.feedback.active && nowMs < state.feedback.expiresAtMs) {
    gfx_->fillRoundRect(12, 46, SCREEN_W - 24, 68, 6, state.feedback.bgColor);
    gfx_->drawRoundRect(12, 46, SCREEN_W - 24, 68, 6, UiColors::TEXT);
    gfx_->setTextColor(UiColors::TEXT);
    gfx_->setTextSize(2);
    gfx_->setCursor(24, 58);
    gfx_->print(truncateText(state.feedback.title, 22));
    gfx_->setTextSize(1);
    gfx_->setCursor(24, 86);
    gfx_->print(truncateText(state.feedback.detail, 42));
  }

  // --------------------------------------------------------------------------
  // 3. Bottom Touch Control Bar (SCAN | NEXT | EMPTY)
  // --------------------------------------------------------------------------
  auto drawButton = [this](const Rect& r, uint16_t bg, const char* label, int16_t textOffsetX) {
    gfx_->fillRoundRect(r.x, r.y, r.w, r.h, 6, bg);
    gfx_->drawRoundRect(r.x, r.y, r.w, r.h, 6, UiColors::BORDER);
    gfx_->setTextColor(UiColors::TEXT);
    gfx_->setTextSize(2);
    gfx_->setCursor(r.x + textOffsetX, r.y + 10);
    gfx_->print(label);
  };

  drawButton(RECT_BTN_SCAN, UiColors::CYAN_DARK, "SCAN", 24);
  drawButton(RECT_BTN_NEXT, UiColors::BORDER, "NEXT", 24);
  drawButton(RECT_BTN_EMPTY, UiColors::AMBER_DARK, "EMPTY", 18);
}
