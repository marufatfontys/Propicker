#include "display_ui.h"

#include <esp_heap_caps.h>
#include <math.h>
#include <string.h>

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

constexpr Rect RECT_BL_BADGE    = {240, 2, 76, 24};

// Login
constexpr Rect RECT_LOGIN_SCAN  = {50, 132, 220, 34};

// ModeSelect
constexpr Rect RECT_MODE_AMB    = {6, 34, 150, 92};
constexpr Rect RECT_MODE_COOL   = {164, 34, 150, 92};
constexpr Rect RECT_MODE_LOGOUT = {6, 132, 140, 34};
constexpr Rect RECT_MODE_SYNC   = {174, 132, 140, 34};

// OrderQueue bottom bar
constexpr Rect RECT_Q_MODE      = {6, 133, 76, 33};
constexpr Rect RECT_Q_PREV      = {88, 133, 66, 33};
constexpr Rect RECT_Q_NEXT      = {160, 133, 66, 33};
constexpr Rect RECT_Q_SYNC      = {232, 133, 82, 33};

// BinGate
constexpr Rect RECT_BIN_SCAN    = {6, 132, 150, 34};
constexpr Rect RECT_BIN_BACK    = {164, 132, 150, 34};

// PickRun
constexpr Rect RECT_PICK_SCAN   = {6, 132, 98, 34};
constexpr Rect RECT_PICK_EMPTY  = {111, 132, 98, 34};
constexpr Rect RECT_PICK_STOP   = {216, 132, 98, 34};

constexpr size_t FB_BYTES = static_cast<size_t>(SCREEN_W) * static_cast<size_t>(SCREEN_H) * sizeof(uint16_t);
constexpr int16_t HEADER_H = 29;  // Anchored top bar during slide transitions

// Crisp 1:1 native-PPI Helvetica proportional fonts (zero blocky pixel scaling!)
const uint8_t* const FONT_XS   = u8g2_font_helvB08_tr;  // 8px bold (badges, header pills)
const uint8_t* const FONT_SM   = u8g2_font_helvR10_tr;  // 10px regular (subtitles, meta)
const uint8_t* const FONT_SM_B = u8g2_font_helvB10_tr;  // 10px bold (compact buttons, nav title)
const uint8_t* const FONT_MD_B = u8g2_font_helvB12_tr;  // 12px bold (order IDs, buttons, items)
const uint8_t* const FONT_LG_B = u8g2_font_helvB14_tr;  // 14px bold (headings, mode cards)
const uint8_t* const FONT_XL_B = u8g2_font_helvB18_tr;  // 18px bold (shelf location code)

uint16_t* allocFrameBuf() {
  uint16_t* ptr = static_cast<uint16_t*>(heap_caps_malloc(FB_BYTES, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT));
  if (!ptr) {
    ptr = static_cast<uint16_t*>(malloc(FB_BYTES));
  }
  return ptr;
}
}  // namespace

bool DisplayUI::begin(uint32_t nowMs) {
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

  panel_ = new Arduino_ST7789(
      bus_, LCD_RST, LCD_ROTATION, true,
      LCD_WIDTH_RAW, LCD_HEIGHT_RAW,
      LCD_COL_OFFSET1, LCD_ROW_OFFSET1,
      LCD_COL_OFFSET2, LCD_ROW_OFFSET2);

  canvas_ = new Arduino_Canvas(SCREEN_W, SCREEN_H, panel_, 0, 0, 0);
  if (!canvas_->begin()) {
    Serial.println("[Display] Arduino_Canvas begin() failed — falling back to direct LCD");
    delete canvas_;
    canvas_ = nullptr;
    if (!panel_->begin()) {
      Serial.println("[Display] Arduino_GFX panel begin() failed!");
      return false;
    }
    gfx_ = panel_;
  } else {
    gfx_ = canvas_;
    prevFb_ = allocFrameBuf();
    nextFb_ = allocFrameBuf();
    Serial.printf("[Display] 60 FPS double-buffered Canvas ready (transitions=%s, PSRAM=%s)\n",
                  (prevFb_ && nextFb_) ? "ON" : "OFF",
                  psramFound() ? "YES" : "NO");
  }

  lastActivityMs_ = nowMs;
  lastBlStepMs_ = nowMs;
  dimmed_ = false;
  setTargetBacklightPercent(BL_PRESETS[brightnessIdx_], true);

  gfx_->fillScreen(UiColors::BG);
  if (canvas_) canvas_->flush();
  return true;
}

void DisplayUI::applyRawDuty(uint8_t duty) {
#if defined(ESP_ARDUINO_VERSION_MAJOR) && (ESP_ARDUINO_VERSION_MAJOR >= 3)
  ledcWrite(PIN_LCD_BL, duty);
#else
  ledcWrite(BL_PWM_LEGACY_CHANNEL, duty);
#endif
}

void DisplayUI::setTargetBacklightPercent(uint8_t percent, bool immediate) {
  uint8_t clamped = percent > 100 ? 100 : percent;
  uint8_t duty = (clamped >= 100)
                     ? 255
                     : static_cast<uint8_t>((static_cast<uint16_t>(clamped) * 255U) / 100U);
  targetBlDuty_ = static_cast<float>(duty);
  if (immediate) {
    currentBlDuty_ = targetBlDuty_;
    applyRawDuty(duty);
  }
}

uint8_t DisplayUI::activeBrightnessPercent() const {
  return dimmed_ ? BL_IDLE_DIM_PERCENT : BL_PRESETS[brightnessIdx_];
}

void DisplayUI::updateIdleDim(uint32_t nowMs) {
  if (!dimmed_ && (nowMs - lastActivityMs_) >= IDLE_DIM_TIMEOUT_MS) {
    dimmed_ = true;
    setTargetBacklightPercent(BL_IDLE_DIM_PERCENT, false);
  }
}

bool DisplayUI::markActivityAndWake(uint32_t nowMs) {
  lastActivityMs_ = nowMs;
  if (dimmed_) {
    dimmed_ = false;
    setTargetBacklightPercent(BL_PRESETS[brightnessIdx_], false);
    return true;
  }
  return false;
}

void DisplayUI::cycleBrightness(uint32_t nowMs) {
  lastActivityMs_ = nowMs;
  dimmed_ = false;
  brightnessIdx_ = (brightnessIdx_ + 1) % BL_PRESET_COUNT;
  setTargetBacklightPercent(BL_PRESETS[brightnessIdx_], false);
}

int DisplayUI::screenDepth(ScreenMode s) const {
  switch (s) {
    case ScreenMode::Login:      return 0;
    case ScreenMode::ModeSelect: return 1;
    case ScreenMode::OrderQueue: return 2;
    case ScreenMode::BinGate:    return 3;
    case ScreenMode::PickRun:    return 4;
  }
  return 0;
}

float DisplayUI::maxOrderScrollPx(const AppState& state) const {
  auto list = state.ordersForActiveMode();
  const float viewportH = static_cast<float>(ORDER_VIEWPORT_BOTTOM - ORDER_LIST_START_Y);
  const float contentH = list.empty()
                             ? 0.0f
                             : (static_cast<float>(list.size() - 1) * ORDER_ROW_PITCH + ORDER_ROW_H);
  return max(0.0f, contentH - viewportH);
}

int DisplayUI::hitTestOrderIndex(int16_t x, int16_t y, const AppState& state) const {
  if (state.screen != ScreenMode::OrderQueue) return -1;
  if (x < 6 || x >= 306 || y < ORDER_VIEWPORT_TOP || y >= ORDER_VIEWPORT_BOTTOM) return -1;

  auto list = state.ordersForActiveMode();
  if (list.empty()) return -1;

  float relY = static_cast<float>(y - ORDER_LIST_START_Y) + state.queueScrollPx;
  if (relY < 0.0f) return -1;
  int idx = static_cast<int>(relY / ORDER_ROW_PITCH);
  float inRow = relY - static_cast<float>(idx) * ORDER_ROW_PITCH;
  if (inRow > static_cast<float>(ORDER_ROW_H)) return -1;  // Tapped inside 4px gap
  if (idx < 0 || idx >= static_cast<int>(list.size())) return -1;
  return idx;
}

UiAction DisplayUI::hitTest(int16_t x, int16_t y, ScreenMode screen) const {
  if (RECT_BL_BADGE.contains(x, y)) return UiAction::Brightness;

  switch (screen) {
    case ScreenMode::Login:
      if (RECT_LOGIN_SCAN.contains(x, y)) return UiAction::Scan;
      break;
    case ScreenMode::ModeSelect:
      if (RECT_MODE_AMB.contains(x, y))    return UiAction::ModeAmbient;
      if (RECT_MODE_COOL.contains(x, y))   return UiAction::ModeCool;
      if (RECT_MODE_LOGOUT.contains(x, y)) return UiAction::Logout;
      if (RECT_MODE_SYNC.contains(x, y))   return UiAction::SyncNow;
      break;
    case ScreenMode::OrderQueue:
      if (RECT_Q_MODE.contains(x, y)) return UiAction::BackToMode;
      if (RECT_Q_PREV.contains(x, y)) return UiAction::QueuePrev;
      if (RECT_Q_NEXT.contains(x, y)) return UiAction::QueueNext;
      if (RECT_Q_SYNC.contains(x, y)) return UiAction::SyncNow;
      break;
    case ScreenMode::BinGate:
      if (RECT_BIN_SCAN.contains(x, y)) return UiAction::Scan;
      if (RECT_BIN_BACK.contains(x, y)) return UiAction::BackToQueue;
      break;
    case ScreenMode::PickRun:
      if (RECT_PICK_SCAN.contains(x, y))  return UiAction::Scan;
      if (RECT_PICK_EMPTY.contains(x, y)) return UiAction::Empty;
      if (RECT_PICK_STOP.contains(x, y))  return UiAction::StopOrder;
      break;
  }
  return UiAction::None;
}

String DisplayUI::truncateToWidth(const String& text, const uint8_t* font, int16_t maxPx) const {
  if (!gfx_ || text.isEmpty() || maxPx <= 0) return text;
  gfx_->setFont(font);
  gfx_->setTextSize(1);
  int16_t x1 = 0, y1 = 0;
  uint16_t w = 0, h = 0;
  gfx_->getTextBounds(text, 0, 0, &x1, &y1, &w, &h);
  if (static_cast<int16_t>(w) <= maxPx) return text;

  String out = text;
  while (out.length() > 1) {
    out.remove(out.length() - 1);
    String candidate = out + "..";
    gfx_->getTextBounds(candidate, 0, 0, &x1, &y1, &w, &h);
    if (static_cast<int16_t>(w) <= maxPx) return candidate;
  }
  return out;
}

uint16_t DisplayUI::categoryColor(const String& category) const {
  if (category == "standard" || category == "schotpoort") return UiColors::GREEN;
  if (category == "herhaal") return UiColors::AMBER;
  if (category == "d2p") return UiColors::CYAN;
  return UiColors::MUTED;
}

void DisplayUI::drawText(int16_t x, int16_t baseY, const uint8_t* font, uint16_t color, const String& text) {
  gfx_->setFont(font);
  gfx_->setTextSize(1);
  gfx_->setTextColor(color);
  gfx_->setCursor(x, baseY);
  gfx_->print(text);
}

void DisplayUI::drawRightText(int16_t rightX, int16_t baseY, const uint8_t* font, uint16_t color, const String& text) {
  gfx_->setFont(font);
  gfx_->setTextSize(1);
  int16_t x1 = 0, y1 = 0;
  uint16_t w = 0, h = 0;
  gfx_->getTextBounds(text, 0, 0, &x1, &y1, &w, &h);
  gfx_->setTextColor(color);
  gfx_->setCursor(rightX - static_cast<int16_t>(w) - x1, baseY);
  gfx_->print(text);
}

void DisplayUI::drawCenteredText(int16_t rx, int16_t ry, int16_t rw, int16_t rh,
                                 const uint8_t* font, uint16_t color, const String& text) {
  gfx_->setFont(font);
  gfx_->setTextSize(1);
  int16_t x1 = 0, y1 = 0;
  uint16_t w = 0, h = 0;
  gfx_->getTextBounds(text, 0, 0, &x1, &y1, &w, &h);
  int16_t cx = rx + (rw - static_cast<int16_t>(w)) / 2 - x1;
  int16_t cy = ry + (rh - static_cast<int16_t>(h)) / 2 - y1;
  gfx_->setTextColor(color);
  gfx_->setCursor(cx, cy);
  gfx_->print(text);
}

void DisplayUI::drawButton(int16_t x, int16_t y, int16_t w, int16_t h,
                           uint16_t bg, const char* label, const uint8_t* font, bool pressed) {
  uint16_t fill = pressed
                      ? (bg == UiColors::CYAN_DARK ? UiColors::CYAN_BRIGHT : UiColors::CARD_PRESSED)
                      : bg;
  uint16_t border = pressed ? UiColors::CYAN : UiColors::BORDER;
  int16_t dy = pressed ? 1 : 0;

  gfx_->fillRoundRect(x, y + dy, w, h, 7, fill);
  gfx_->drawRoundRect(x, y + dy, w, h, 7, border);
  drawCenteredText(x, y + dy, w, h, font, UiColors::TEXT, label);
}

void DisplayUI::drawHeader(const AppState& state, uint32_t nowMs, const String& centerLabel) {
  gfx_->fillRect(0, 0, SCREEN_W, 28, UiColors::CARD);
  gfx_->drawFastHLine(0, 28, SCREEN_W, UiColors::BORDER);

  const bool synced = state.isSynced(nowMs);
  String syncLabel = synced ? "SYNCED" : ("OFFLINE(" + String(state.unsyncedEvents) + ")");
  uint16_t syncColor = synced ? UiColors::GREEN
                              : (state.unsyncedEvents > 0 ? UiColors::RED : UiColors::AMBER);

  gfx_->fillRoundRect(4, 4, 88, 20, 5, syncColor);
  drawCenteredText(4, 4, 88, 20, FONT_XS, UiColors::BG, truncateToWidth(syncLabel, FONT_XS, 80));

  String navTitle = truncateToWidth(centerLabel, FONT_SM_B, 140);
  drawCenteredText(96, 2, 142, 24, FONT_SM_B, UiColors::TEXT, navTitle);

  bool blPressed = (state.pressedActionId == static_cast<int>(UiAction::Brightness));
  gfx_->fillRoundRect(RECT_BL_BADGE.x, RECT_BL_BADGE.y + 2, RECT_BL_BADGE.w, 20, 5,
                      blPressed ? UiColors::CARD_PRESSED : UiColors::BORDER);
  if (blPressed) {
    gfx_->drawRoundRect(RECT_BL_BADGE.x, RECT_BL_BADGE.y + 2, RECT_BL_BADGE.w, 20, 5, UiColors::CYAN);
  }
  char blBuf[16];
  snprintf(blBuf, sizeof(blBuf), "BL:%u%%", activeBrightnessPercent());
  drawCenteredText(RECT_BL_BADGE.x, RECT_BL_BADGE.y + 2, RECT_BL_BADGE.w, 20, FONT_XS, UiColors::CYAN, blBuf);
}

void DisplayUI::renderLogin(const AppState& state) {
  gfx_->fillRoundRect(6, 33, SCREEN_W - 12, 93, 8, UiColors::CARD);
  gfx_->drawRoundRect(6, 33, SCREEN_W - 12, 93, 8, UiColors::CYAN);

  drawCenteredText(6, 38, SCREEN_W - 12, 16, FONT_XS, UiColors::MUTED, "PHARMAPICK WRISTBAND");
  drawCenteredText(6, 56, SCREEN_W - 12, 24, FONT_LG_B, UiColors::CYAN, "Scan Employee QR");
  drawCenteredText(6, 84, SCREEN_W - 12, 16, FONT_SM, UiColors::TEXT, "Hold badge in front of scanner");

  String setupHint = state.cloud.hasCloudUrl()
                         ? "Cloud Ready  |  Setup: 192.168.4.1"
                         : "Setup WiFi/Cloud: http://192.168.4.1";
  drawCenteredText(6, 104, SCREEN_W - 12, 16, FONT_XS, UiColors::MUTED,
                   truncateToWidth(setupHint, FONT_XS, SCREEN_W - 24));

  drawButton(RECT_LOGIN_SCAN.x, RECT_LOGIN_SCAN.y, RECT_LOGIN_SCAN.w, RECT_LOGIN_SCAN.h,
             UiColors::CYAN_DARK, "SCAN BADGE (~T.)", FONT_MD_B,
             state.pressedActionId == static_cast<int>(UiAction::Scan));
}

void DisplayUI::renderModeSelect(const AppState& state) {
  int ambCount = state.countOrdersForMode("ambient");
  int coolCount = state.countOrdersForMode("cool");
  bool ambPressed = (state.pressedActionId == static_cast<int>(UiAction::ModeAmbient));
  bool coolPressed = (state.pressedActionId == static_cast<int>(UiAction::ModeCool));

  // Left Card: AMBIENT
  int16_t ay = RECT_MODE_AMB.y + (ambPressed ? 1 : 0);
  gfx_->fillRoundRect(RECT_MODE_AMB.x, ay, RECT_MODE_AMB.w, RECT_MODE_AMB.h, 9,
                      ambPressed ? UiColors::CARD_PRESSED : UiColors::CARD);
  gfx_->drawRoundRect(RECT_MODE_AMB.x, ay, RECT_MODE_AMB.w, RECT_MODE_AMB.h, 9,
                      ambPressed ? UiColors::TEXT : UiColors::AMBER);
  drawCenteredText(RECT_MODE_AMB.x, ay + 12, RECT_MODE_AMB.w, 22, FONT_LG_B, UiColors::AMBER, "AMBIENT");
  drawCenteredText(RECT_MODE_AMB.x, ay + 40, RECT_MODE_AMB.w, 16, FONT_SM, UiColors::MUTED, "Zone 1.x Shelf");
  drawCenteredText(RECT_MODE_AMB.x, ay + 62, RECT_MODE_AMB.w, 20, FONT_MD_B, UiColors::TEXT,
                   String(ambCount) + (ambCount == 1 ? " open order" : " open orders"));

  // Right Card: COOL
  int16_t cy = RECT_MODE_COOL.y + (coolPressed ? 1 : 0);
  gfx_->fillRoundRect(RECT_MODE_COOL.x, cy, RECT_MODE_COOL.w, RECT_MODE_COOL.h, 9,
                      coolPressed ? UiColors::CARD_PRESSED : UiColors::CARD);
  gfx_->drawRoundRect(RECT_MODE_COOL.x, cy, RECT_MODE_COOL.w, RECT_MODE_COOL.h, 9,
                      coolPressed ? UiColors::TEXT : UiColors::CYAN);
  drawCenteredText(RECT_MODE_COOL.x, cy + 12, RECT_MODE_COOL.w, 22, FONT_LG_B, UiColors::CYAN, "COOL");
  drawCenteredText(RECT_MODE_COOL.x, cy + 40, RECT_MODE_COOL.w, 16, FONT_SM, UiColors::MUTED, "Zone 2.x Cold");
  drawCenteredText(RECT_MODE_COOL.x, cy + 62, RECT_MODE_COOL.w, 20, FONT_MD_B, UiColors::TEXT,
                   String(coolCount) + (coolCount == 1 ? " open order" : " open orders"));

  drawButton(RECT_MODE_LOGOUT.x, RECT_MODE_LOGOUT.y, RECT_MODE_LOGOUT.w, RECT_MODE_LOGOUT.h,
             UiColors::BORDER, "LOGOUT", FONT_MD_B,
             state.pressedActionId == static_cast<int>(UiAction::Logout));
  drawButton(RECT_MODE_SYNC.x, RECT_MODE_SYNC.y, RECT_MODE_SYNC.w, RECT_MODE_SYNC.h,
             UiColors::CYAN_DARK, "SYNC", FONT_MD_B,
             state.pressedActionId == static_cast<int>(UiAction::SyncNow));
}

void DisplayUI::renderOrderQueue(const AppState& state) {
  auto list = state.ordersForActiveMode();

  if (list.empty()) {
    gfx_->fillRoundRect(6, 36, SCREEN_W - 12, 86, 8, UiColors::CARD);
    gfx_->drawRoundRect(6, 36, SCREEN_W - 12, 86, 8, UiColors::BORDER);
    drawCenteredText(6, 52, SCREEN_W - 12, 22, FONT_LG_B, UiColors::GREEN, "No Open Orders");
    drawCenteredText(6, 82, SCREEN_W - 12, 18, FONT_SM, UiColors::MUTED, "Place orders on /portal or tap SYNC");
  } else {
    for (size_t i = 0; i < list.size(); ++i) {
      int16_t rowY = ORDER_LIST_START_Y + static_cast<int16_t>(roundf(static_cast<float>(i) * ORDER_ROW_PITCH - state.queueScrollPx));
      if (rowY + ORDER_ROW_H <= ORDER_VIEWPORT_TOP - 2 || rowY >= ORDER_VIEWPORT_BOTTOM + 2) {
        continue;
      }

      const OrderSummary* o = list[i];
      bool pressed = (state.pressedOrderIndex == static_cast<int>(i));
      const int16_t rx = 6;
      const int16_t rw = 300;
      const int16_t rh = ORDER_ROW_H;

      gfx_->fillRoundRect(rx, rowY, rw, rh, 6, pressed ? UiColors::CARD_PRESSED : UiColors::CARD);
      gfx_->drawRoundRect(rx, rowY, rw, rh, 6,
                          pressed ? UiColors::CYAN : (o->pickingActive ? UiColors::CYAN : UiColors::BORDER));
      gfx_->fillRoundRect(rx + 2, rowY + 4, 5, rh - 8, 2, categoryColor(o->category));

      drawText(rx + 14, rowY + 20, FONT_MD_B, UiColors::TEXT,
               truncateToWidth(o->orderNumber, FONT_MD_B, 114));

      String catUpper = o->category;
      catUpper.toUpperCase();
      drawText(rx + 132, rowY + 19, FONT_XS, categoryColor(o->category),
               truncateToWidth(catUpper, FONT_XS, 76));

      char qtyBuf[20];
      snprintf(qtyBuf, sizeof(qtyBuf), "%d/%d u", o->pickedQty, o->totalQty);
      drawRightText(rx + 272, rowY + 19, FONT_SM, UiColors::MUTED, qtyBuf);
      drawText(rx + 282, rowY + 20, FONT_MD_B, UiColors::CYAN, ">");
    }

    // Smooth continuous right-edge scrollbar track + sliding cyan thumb
    constexpr int16_t trackX = 310;
    constexpr int16_t trackY = 32;
    constexpr int16_t trackW = 5;
    constexpr int16_t trackH = 94;
    gfx_->fillRoundRect(trackX, trackY, trackW, trackH, 2, UiColors::BORDER);

    float maxPx = maxOrderScrollPx(state);
    if (maxPx > 1.0f) {
      float viewportH = static_cast<float>(ORDER_VIEWPORT_BOTTOM - ORDER_LIST_START_Y);
      float totalH = maxPx + viewportH;
      int16_t thumbH = max(static_cast<int16_t>(20),
                           static_cast<int16_t>(roundf(trackH * (viewportH / totalH))));
      float frac = constrain(state.queueScrollPx / maxPx, 0.0f, 1.0f);
      int16_t thumbY = trackY + static_cast<int16_t>(roundf(frac * static_cast<float>(trackH - thumbH)));
      gfx_->fillRoundRect(trackX, thumbY, trackW, thumbH, 2, UiColors::CYAN);
    } else {
      gfx_->fillRoundRect(trackX, trackY, trackW, trackH, 2, UiColors::CYAN_DARK);
    }
  }

  // Opaque bottom toolbar cleanly masks any scrolled cards peeking past ORDER_VIEWPORT_BOTTOM
  gfx_->fillRect(0, ORDER_VIEWPORT_BOTTOM, SCREEN_W, SCREEN_H - ORDER_VIEWPORT_BOTTOM, UiColors::BG);
  gfx_->drawFastHLine(0, ORDER_VIEWPORT_BOTTOM, SCREEN_W, UiColors::BORDER);

  drawButton(RECT_Q_MODE.x, RECT_Q_MODE.y, RECT_Q_MODE.w, RECT_Q_MODE.h, UiColors::BORDER, "MODE", FONT_SM_B,
             state.pressedActionId == static_cast<int>(UiAction::BackToMode));
  drawButton(RECT_Q_PREV.x, RECT_Q_PREV.y, RECT_Q_PREV.w, RECT_Q_PREV.h, UiColors::BORDER, "UP", FONT_SM_B,
             state.pressedActionId == static_cast<int>(UiAction::QueuePrev));
  drawButton(RECT_Q_NEXT.x, RECT_Q_NEXT.y, RECT_Q_NEXT.w, RECT_Q_NEXT.h, UiColors::BORDER, "DOWN", FONT_SM_B,
             state.pressedActionId == static_cast<int>(UiAction::QueueNext));
  drawButton(RECT_Q_SYNC.x, RECT_Q_SYNC.y, RECT_Q_SYNC.w, RECT_Q_SYNC.h, UiColors::CYAN_DARK, "SYNC", FONT_SM_B,
             state.pressedActionId == static_cast<int>(UiAction::SyncNow));
}

void DisplayUI::renderBinGate(const AppState& state) {
  gfx_->fillRoundRect(6, 33, SCREEN_W - 12, 93, 8, UiColors::CARD);
  gfx_->drawRoundRect(6, 33, SCREEN_W - 12, 93, 8, categoryColor(state.activeOrderCategory));

  drawText(16, 54, FONT_MD_B, UiColors::CYAN, state.activeOrderNumber);

  String cat = state.activeOrderCategory;
  cat.toUpperCase();
  drawRightText(SCREEN_W - 16, 53, FONT_XS, categoryColor(state.activeOrderCategory), cat);

  bool resuming = !state.activeOrderBinsCsv.isEmpty();
  drawText(16, 84, FONT_LG_B, UiColors::TEXT,
           resuming ? "Scan Order Bin QR" : "Scan Packing Bin QR");

  String sub = resuming
                   ? ("Existing bin: " + state.activeOrderBinsCsv)
                   : "Scan any free tote (PCK-BIN-001..020)";
  drawText(16, 108, FONT_SM, UiColors::MUTED, truncateToWidth(sub, FONT_SM, SCREEN_W - 32));

  drawButton(RECT_BIN_SCAN.x, RECT_BIN_SCAN.y, RECT_BIN_SCAN.w, RECT_BIN_SCAN.h,
             UiColors::CYAN_DARK, "SCAN (~T.)", FONT_MD_B,
             state.pressedActionId == static_cast<int>(UiAction::Scan));
  drawButton(RECT_BIN_BACK.x, RECT_BIN_BACK.y, RECT_BIN_BACK.w, RECT_BIN_BACK.h,
             UiColors::BORDER, "BACK", FONT_MD_B,
             state.pressedActionId == static_cast<int>(UiAction::BackToQueue));
}

void DisplayUI::renderPickRun(const AppState& state) {
  gfx_->fillRoundRect(6, 33, SCREEN_W - 12, 93, 8, UiColors::CARD);
  gfx_->drawRoundRect(6, 33, SCREEN_W - 12, 93, 8, categoryColor(state.activeOrderCategory));

  const PickTask* task = state.currentTask();
  if (!state.tasksLoadedForOrder || !task) {
    drawCenteredText(6, 54, SCREEN_W - 12, 22, FONT_LG_B, UiColors::CYAN, "Syncing Order...");
    drawCenteredText(6, 82, SCREEN_W - 12, 18, FONT_SM, UiColors::MUTED,
                     "Fetching walk-order lines from EduCloud");
  } else if (state.pickStage == PickStage::Location) {
    gfx_->fillRoundRect(14, 39, 126, 18, 4, UiColors::CYAN_DARK);
    drawCenteredText(14, 39, 126, 18, FONT_XS, UiColors::TEXT, "STEP 1: SCAN LOC");

    drawRightText(SCREEN_W - 14, 52, FONT_XS, UiColors::MUTED,
                  truncateToWidth("BIN " + state.activeOrderBinsCsv, FONT_XS, 152));

    drawText(14, 83, FONT_XL_B, UiColors::CYAN, truncateToWidth(task->location, FONT_XL_B, 165));

    char qtyBuf[24];
    snprintf(qtyBuf, sizeof(qtyBuf), "QTY %d/%d", task->qtyPicked, task->qtyReq);
    drawRightText(SCREEN_W - 14, 82, FONT_LG_B, UiColors::TEXT, qtyBuf);

    drawText(14, 102, FONT_SM_B, UiColors::TEXT, truncateToWidth(task->name, FONT_SM_B, SCREEN_W - 28));
    drawText(14, 118, FONT_XS, UiColors::MUTED, "SKU: " + task->sku);
  } else {
    gfx_->fillRoundRect(14, 39, 118, 18, 4, UiColors::GREEN);
    drawCenteredText(14, 39, 118, 18, FONT_XS, UiColors::BG,
                     truncateToWidth("LOC " + task->location, FONT_XS, 110));

    drawRightText(SCREEN_W - 14, 52, FONT_XS, UiColors::CYAN, "STEP 2: SCAN PACK");

    drawText(14, 78, FONT_MD_B, UiColors::TEXT, truncateToWidth(task->name, FONT_MD_B, SCREEN_W - 28));
    drawText(14, 98, FONT_SM, UiColors::MUTED, "SKU/GS1: " + truncateToWidth(task->sku, FONT_SM, 120));

    char qtyBuf[24];
    snprintf(qtyBuf, sizeof(qtyBuf), "QTY %d/%d", task->qtyPicked, task->qtyReq);
    drawRightText(SCREEN_W - 14, 100, FONT_LG_B, UiColors::TEXT, qtyBuf);

    const int16_t barX = 14, barY = 111, barW = 292, barH = 8;
    gfx_->fillRoundRect(barX, barY, barW, barH, 4, UiColors::BG);
    if (task->qtyReq > 0 && task->qtyPicked > 0) {
      int16_t fillW = static_cast<int16_t>((static_cast<int32_t>(barW) * task->qtyPicked) / task->qtyReq);
      if (fillW > barW) fillW = barW;
      gfx_->fillRoundRect(barX, barY, fillW, barH, 4, UiColors::GREEN);
    }
  }

  drawButton(RECT_PICK_SCAN.x, RECT_PICK_SCAN.y, RECT_PICK_SCAN.w, RECT_PICK_SCAN.h,
             UiColors::CYAN_DARK, "SCAN", FONT_MD_B,
             state.pressedActionId == static_cast<int>(UiAction::Scan));
  drawButton(RECT_PICK_EMPTY.x, RECT_PICK_EMPTY.y, RECT_PICK_EMPTY.w, RECT_PICK_EMPTY.h,
             state.emptyConfirmArmed ? UiColors::RED : UiColors::AMBER_DARK,
             state.emptyConfirmArmed ? "CONFIRM?" : "EMPTY",
             state.emptyConfirmArmed ? FONT_SM_B : FONT_MD_B,
             state.pressedActionId == static_cast<int>(UiAction::Empty));
  drawButton(RECT_PICK_STOP.x, RECT_PICK_STOP.y, RECT_PICK_STOP.w, RECT_PICK_STOP.h,
             UiColors::BORDER, "STOP", FONT_MD_B,
             state.pressedActionId == static_cast<int>(UiAction::StopOrder));
}

void DisplayUI::renderFrameToCanvas(const AppState& state, uint32_t nowMs) {
  gfx_->fillScreen(UiColors::BG);

  String centerLabel;
  switch (state.screen) {
    case ScreenMode::Login:
      centerLabel = "LOGIN";
      break;
    case ScreenMode::ModeSelect:
      centerLabel = state.activePicker;
      break;
    case ScreenMode::OrderQueue:
      centerLabel = (state.activeMode == "cool" ? "COOL QUEUE" : "AMBIENT QUEUE");
      break;
    case ScreenMode::BinGate:
      centerLabel = state.activeOrderNumber;
      break;
    case ScreenMode::PickRun:
      centerLabel = state.activeOrderNumber + " (" +
                    String(state.currentTaskIndex + 1) + "/" +
                    String(max(1, static_cast<int>(state.tasks.size()))) + ")";
      break;
  }

  // Draw screen body FIRST so opaque Header cleanly clips scrolled rows above y = 29
  switch (state.screen) {
    case ScreenMode::Login:      renderLogin(state); break;
    case ScreenMode::ModeSelect: renderModeSelect(state); break;
    case ScreenMode::OrderQueue: renderOrderQueue(state); break;
    case ScreenMode::BinGate:    renderBinGate(state); break;
    case ScreenMode::PickRun:    renderPickRun(state); break;
  }

  drawHeader(state, nowMs, centerLabel);

  if (state.feedback.active && nowMs < state.feedback.expiresAtMs) {
    gfx_->fillRoundRect(10, 34, SCREEN_W - 20, 46, 8, state.feedback.bgColor);
    gfx_->drawRoundRect(10, 34, SCREEN_W - 20, 46, 8, UiColors::TEXT);
    drawText(18, 54, FONT_MD_B, UiColors::TEXT,
             truncateToWidth(state.feedback.title, FONT_MD_B, SCREEN_W - 36));
    drawText(18, 72, FONT_SM, UiColors::TEXT,
             truncateToWidth(state.feedback.detail, FONT_SM, SCREEN_W - 36));
  }
}

void DisplayUI::compositeSlideFrame(uint32_t nowMs) {
  if (!canvas_ || !prevFb_ || !nextFb_) {
    slideActive_ = false;
    return;
  }

  float t = static_cast<float>(nowMs - slideStartMs_) / static_cast<float>(slideDurationMs_);
  if (t >= 1.0f) {
    memcpy(canvas_->getFramebuffer(), nextFb_, FB_BYTES);
    canvas_->flush();
    slideActive_ = false;
    return;
  }

  // Cubic ease-out (fast start, silky deceleration like iOS/Android navigation transitions)
  float inv = 1.0f - t;
  float ease = 1.0f - (inv * inv * inv);
  int16_t shift = static_cast<int16_t>(roundf(ease * static_cast<float>(SCREEN_W)));
  shift = constrain(shift, static_cast<int16_t>(0), static_cast<int16_t>(SCREEN_W));

  uint16_t* dst = canvas_->getFramebuffer();

  // Keep Header anchored (y = 0 .. HEADER_H - 1)
  memcpy(dst, nextFb_, static_cast<size_t>(HEADER_H) * static_cast<size_t>(SCREEN_W) * sizeof(uint16_t));

  // Slide body scanlines horizontally
  for (int16_t y = HEADER_H; y < SCREEN_H; ++y) {
    uint16_t* dRow = dst + static_cast<size_t>(y) * SCREEN_W;
    const uint16_t* pRow = prevFb_ + static_cast<size_t>(y) * SCREEN_W;
    const uint16_t* nRow = nextFb_ + static_cast<size_t>(y) * SCREEN_W;

    if (slideDir_ > 0) {
      // Forward: prev slides left, next enters from right
      int16_t prevW = SCREEN_W - shift;
      if (prevW > 0) {
        memcpy(dRow, pRow + shift, static_cast<size_t>(prevW) * sizeof(uint16_t));
      }
      if (shift > 0) {
        memcpy(dRow + prevW, nRow, static_cast<size_t>(shift) * sizeof(uint16_t));
      }
      if (prevW > 0 && prevW < SCREEN_W) {
        dRow[prevW] = UiColors::CYAN_DARK;
      }
    } else {
      // Back: prev slides right, next enters from left
      int16_t prevW = SCREEN_W - shift;
      if (shift > 0) {
        memcpy(dRow, nRow + prevW, static_cast<size_t>(shift) * sizeof(uint16_t));
      }
      if (prevW > 0) {
        memcpy(dRow + shift, pRow, static_cast<size_t>(prevW) * sizeof(uint16_t));
      }
      if (shift > 0 && shift < SCREEN_W) {
        dRow[shift] = UiColors::CYAN_DARK;
      }
    }
  }

  canvas_->flush();
}

void DisplayUI::render(const AppState& state, uint32_t nowMs) {
  if (!gfx_) return;

  // Trigger smooth horizontal slide animation when navigating to a different screen
  if (hasRenderedOnce_ && state.screen != lastScreen_ && canvas_ && prevFb_ && nextFb_) {
    // Capture exact pixels currently visible on screen as the outgoing frame
    memcpy(prevFb_, canvas_->getFramebuffer(), FB_BYTES);
    renderFrameToCanvas(state, nowMs);
    memcpy(nextFb_, canvas_->getFramebuffer(), FB_BYTES);

    slideDir_ = (screenDepth(state.screen) >= screenDepth(lastScreen_)) ? +1 : -1;
    slideStartMs_ = nowMs;
    slideActive_ = true;
    lastAnimFrameMs_ = nowMs;
    lastScreen_ = state.screen;
    compositeSlideFrame(nowMs);
    return;
  }

  // If state updates mid-slide (e.g., cloud tasks arrive), silently update target snapshot
  if (slideActive_ && canvas_ && nextFb_) {
    renderFrameToCanvas(state, nowMs);
    memcpy(nextFb_, canvas_->getFramebuffer(), FB_BYTES);
    compositeSlideFrame(nowMs);
    return;
  }

  renderFrameToCanvas(state, nowMs);
  if (canvas_) {
    canvas_->flush();
  }
  hasRenderedOnce_ = true;
  lastScreen_ = state.screen;
}

bool DisplayUI::tick(uint32_t nowMs) {
  bool active = false;

  // 1. Smooth flicker-free backlight ramping (~60 FPS)
  if (fabsf(currentBlDuty_ - targetBlDuty_) > 0.5f && (nowMs - lastBlStepMs_) >= 16) {
    lastBlStepMs_ = nowMs;
    float diff = targetBlDuty_ - currentBlDuty_;
    float step = diff * 0.28f;
    if (fabsf(step) < 1.5f) step = (diff > 0.0f) ? 1.5f : -1.5f;
    if (fabsf(step) >= fabsf(diff)) {
      currentBlDuty_ = targetBlDuty_;
    } else {
      currentBlDuty_ += step;
    }
    applyRawDuty(static_cast<uint8_t>(roundf(constrain(currentBlDuty_, 0.0f, 255.0f))));
    active = true;
  }

  // 2. Smooth 60 FPS screen-slide transition (~16 ms frame pacing)
  if (slideActive_ && (nowMs - lastAnimFrameMs_) >= 16) {
    lastAnimFrameMs_ = nowMs;
    compositeSlideFrame(nowMs);
    active = true;
  }

  return active || slideActive_;
}
