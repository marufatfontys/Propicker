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

constexpr Rect RECT_BL_BADGE    = {240, 2, 76, 24};

// Login
constexpr Rect RECT_LOGIN_SCAN  = {50, 132, 220, 34};

// ModeSelect
constexpr Rect RECT_MODE_AMB    = {6, 34, 150, 92};
constexpr Rect RECT_MODE_COOL   = {164, 34, 150, 92};
constexpr Rect RECT_MODE_LOGOUT = {6, 132, 140, 34};
constexpr Rect RECT_MODE_SYNC   = {174, 132, 140, 34};

// OrderQueue (3 visible rows + right-edge scrollbar)
constexpr Rect RECT_Q_ROW0      = {6, 32, 300, 30};
constexpr Rect RECT_Q_ROW1      = {6, 65, 300, 30};
constexpr Rect RECT_Q_ROW2      = {6, 98, 300, 30};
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

  gfx_ = new Arduino_ST7789(
      bus_, LCD_RST, LCD_ROTATION, true,
      LCD_WIDTH_RAW, LCD_HEIGHT_RAW,
      LCD_COL_OFFSET1, LCD_ROW_OFFSET1,
      LCD_COL_OFFSET2, LCD_ROW_OFFSET2);

  if (!gfx_->begin()) {
    Serial.println("[Display] Arduino_GFX begin() failed!");
    return false;
  }

  lastActivityMs_ = nowMs;
  dimmed_ = false;
  applyBacklightPercent(BL_PRESETS[brightnessIdx_]);
  gfx_->fillScreen(UiColors::BG);
  Serial.println("[Display] PharmaPick 5-screen 320x170 UI initialized");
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
  }
}

bool DisplayUI::markActivityAndWake(uint32_t nowMs) {
  lastActivityMs_ = nowMs;
  if (dimmed_) {
    dimmed_ = false;
    applyBacklightPercent(BL_PRESETS[brightnessIdx_]);
    return true;
  }
  return false;
}

void DisplayUI::cycleBrightness(uint32_t nowMs) {
  lastActivityMs_ = nowMs;
  dimmed_ = false;
  brightnessIdx_ = (brightnessIdx_ + 1) % BL_PRESET_COUNT;
  applyBacklightPercent(BL_PRESETS[brightnessIdx_]);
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
      if (RECT_Q_ROW0.contains(x, y)) return UiAction::QueueRow0;
      if (RECT_Q_ROW1.contains(x, y)) return UiAction::QueueRow1;
      if (RECT_Q_ROW2.contains(x, y)) return UiAction::QueueRow2;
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

String DisplayUI::truncateText(const String& text, size_t maxChars) const {
  if (text.length() <= maxChars) return text;
  if (maxChars <= 3) return text.substring(0, maxChars);
  return text.substring(0, maxChars - 2) + "..";
}

uint16_t DisplayUI::categoryColor(const String& category) const {
  if (category == "standard" || category == "schotpoort") return UiColors::GREEN;
  if (category == "herhaal") return UiColors::AMBER;
  if (category == "d2p") return UiColors::CYAN;
  return UiColors::MUTED;
}

void DisplayUI::drawButton(int16_t x, int16_t y, int16_t w, int16_t h, uint16_t bg, const char* label, uint8_t textSize) {
  gfx_->fillRoundRect(x, y, w, h, 6, bg);
  gfx_->drawRoundRect(x, y, w, h, 6, UiColors::BORDER);
  gfx_->setTextColor(UiColors::TEXT);
  gfx_->setTextSize(textSize);
  int16_t charW = 6 * textSize;
  int16_t charH = 8 * textSize;
  int16_t textW = static_cast<int16_t>(strlen(label)) * charW;
  int16_t tx = x + max(static_cast<int16_t>(4), static_cast<int16_t>((w - textW) / 2));
  int16_t ty = y + (h - charH) / 2;
  gfx_->setCursor(tx, ty);
  gfx_->print(label);
}

void DisplayUI::drawHeader(const AppState& state, uint32_t nowMs, const String& centerLabel) {
  gfx_->fillRect(0, 0, SCREEN_W, 28, UiColors::CARD);
  gfx_->drawFastHLine(0, 28, SCREEN_W, UiColors::BORDER);

  const bool synced = state.isSynced(nowMs);
  String syncLabel = synced ? "SYNCED" : ("OFFLINE(" + String(state.unsyncedEvents) + ")");
  uint16_t syncColor = synced ? UiColors::GREEN
                              : (state.unsyncedEvents > 0 ? UiColors::RED : UiColors::AMBER);

  gfx_->fillRoundRect(4, 4, 96, 20, 4, syncColor);
  gfx_->setTextColor(UiColors::BG);
  gfx_->setTextSize(1);
  gfx_->setCursor(10, 10);
  gfx_->print(truncateText(syncLabel, 14));

  gfx_->setTextColor(UiColors::TEXT);
  gfx_->setTextSize(1);
  gfx_->setCursor(108, 10);
  gfx_->print(truncateText(centerLabel, 20));

  gfx_->fillRoundRect(RECT_BL_BADGE.x, RECT_BL_BADGE.y + 2, RECT_BL_BADGE.w, 20, 4, UiColors::BORDER);
  gfx_->setTextColor(UiColors::CYAN);
  gfx_->setTextSize(1);
  gfx_->setCursor(RECT_BL_BADGE.x + 8, 10);
  gfx_->printf("BL:%3u%%", activeBrightnessPercent());
}

void DisplayUI::renderLogin(const AppState& state) {
  gfx_->fillRoundRect(6, 33, SCREEN_W - 12, 93, 6, UiColors::CARD);
  gfx_->drawRoundRect(6, 33, SCREEN_W - 12, 93, 6, UiColors::CYAN);

  gfx_->setTextColor(UiColors::MUTED);
  gfx_->setTextSize(1);
  gfx_->setCursor(92, 43);
  gfx_->print("PHARMAPICK WRISTBAND");

  gfx_->setTextColor(UiColors::CYAN);
  gfx_->setTextSize(2);
  gfx_->setCursor(38, 62);
  gfx_->print("SCAN EMPLOYEE QR");

  gfx_->setTextColor(UiColors::TEXT);
  gfx_->setTextSize(1);
  gfx_->setCursor(54, 88);
  gfx_->print("Hold badge in front of scanner");

  gfx_->setTextColor(UiColors::MUTED);
  gfx_->setCursor(34, 108);
  String setupHint = state.cloud.hasCloudUrl()
                         ? ("Cloud Ready · Setup 192.168.4.1")
                         : ("Setup WiFi/Cloud: http://192.168.4.1");
  gfx_->print(truncateText(setupHint, 42));

  drawButton(RECT_LOGIN_SCAN.x, RECT_LOGIN_SCAN.y, RECT_LOGIN_SCAN.w, RECT_LOGIN_SCAN.h,
             UiColors::CYAN_DARK, "SCAN BADGE (~T.)", 2);
}

void DisplayUI::renderModeSelect(const AppState& state) {
  int ambCount = state.countOrdersForMode("ambient");
  int coolCount = state.countOrdersForMode("cool");

  // Left Card: AMBIENT
  gfx_->fillRoundRect(RECT_MODE_AMB.x, RECT_MODE_AMB.y, RECT_MODE_AMB.w, RECT_MODE_AMB.h, 8, UiColors::CARD);
  gfx_->drawRoundRect(RECT_MODE_AMB.x, RECT_MODE_AMB.y, RECT_MODE_AMB.w, RECT_MODE_AMB.h, 8, UiColors::AMBER);
  gfx_->setTextColor(UiColors::AMBER);
  gfx_->setTextSize(2);
  gfx_->setCursor(RECT_MODE_AMB.x + 28, RECT_MODE_AMB.y + 18);
  gfx_->print("AMBIENT");
  gfx_->setTextColor(UiColors::MUTED);
  gfx_->setTextSize(1);
  gfx_->setCursor(RECT_MODE_AMB.x + 22, RECT_MODE_AMB.y + 46);
  gfx_->print("Zone 1.x Shelf-Stable");
  gfx_->setTextColor(UiColors::TEXT);
  gfx_->setTextSize(2);
  gfx_->setCursor(RECT_MODE_AMB.x + 26, RECT_MODE_AMB.y + 64);
  gfx_->printf("%d open", ambCount);

  // Right Card: COOL
  gfx_->fillRoundRect(RECT_MODE_COOL.x, RECT_MODE_COOL.y, RECT_MODE_COOL.w, RECT_MODE_COOL.h, 8, UiColors::CARD);
  gfx_->drawRoundRect(RECT_MODE_COOL.x, RECT_MODE_COOL.y, RECT_MODE_COOL.w, RECT_MODE_COOL.h, 8, UiColors::CYAN);
  gfx_->setTextColor(UiColors::CYAN);
  gfx_->setTextSize(2);
  gfx_->setCursor(RECT_MODE_COOL.x + 48, RECT_MODE_COOL.y + 18);
  gfx_->print("COOL");
  gfx_->setTextColor(UiColors::MUTED);
  gfx_->setTextSize(1);
  gfx_->setCursor(RECT_MODE_COOL.x + 26, RECT_MODE_COOL.y + 46);
  gfx_->print("Zone 2.x Cold-Chain");
  gfx_->setTextColor(UiColors::TEXT);
  gfx_->setTextSize(2);
  gfx_->setCursor(RECT_MODE_COOL.x + 26, RECT_MODE_COOL.y + 64);
  gfx_->printf("%d open", coolCount);

  drawButton(RECT_MODE_LOGOUT.x, RECT_MODE_LOGOUT.y, RECT_MODE_LOGOUT.w, RECT_MODE_LOGOUT.h,
             UiColors::BORDER, "LOGOUT", 2);
  drawButton(RECT_MODE_SYNC.x, RECT_MODE_SYNC.y, RECT_MODE_SYNC.w, RECT_MODE_SYNC.h,
             UiColors::CYAN_DARK, "SYNC", 2);
}

void DisplayUI::renderOrderQueue(const AppState& state) {
  auto list = state.ordersForActiveMode();
  const int maxOffset = max(0, static_cast<int>(list.size()) - 3);
  const int offset = constrain(state.queueScrollOffset, 0, maxOffset);
  const Rect rows[3] = {RECT_Q_ROW0, RECT_Q_ROW1, RECT_Q_ROW2};

  if (list.empty()) {
    gfx_->fillRoundRect(6, 36, SCREEN_W - 12, 88, 6, UiColors::CARD);
    gfx_->drawRoundRect(6, 36, SCREEN_W - 12, 88, 6, UiColors::BORDER);
    gfx_->setTextColor(UiColors::GREEN);
    gfx_->setTextSize(2);
    gfx_->setCursor(44, 62);
    gfx_->print("NO OPEN ORDERS");
    gfx_->setTextColor(UiColors::MUTED);
    gfx_->setTextSize(1);
    gfx_->setCursor(42, 90);
    gfx_->print("Place orders on /portal or tap SYNC");
  } else {
    for (int i = 0; i < 3; ++i) {
      size_t idx = static_cast<size_t>(offset + i);
      if (idx >= list.size()) break;
      const OrderSummary* o = list[idx];
      const Rect& r = rows[i];

      gfx_->fillRoundRect(r.x, r.y, r.w, r.h, 5, UiColors::CARD);
      gfx_->drawRoundRect(r.x, r.y, r.w, r.h, 5, o->pickingActive ? UiColors::CYAN : UiColors::BORDER);
      // Colored category indicator bar on left edge
      gfx_->fillRoundRect(r.x + 2, r.y + 3, 5, r.h - 6, 2, categoryColor(o->category));

      gfx_->setTextColor(UiColors::TEXT);
      gfx_->setTextSize(2);
      gfx_->setCursor(r.x + 14, r.y + 7);
      gfx_->print(truncateText(o->orderNumber, 10));

      gfx_->setTextColor(categoryColor(o->category));
      gfx_->setTextSize(1);
      gfx_->setCursor(r.x + 144, r.y + 11);
      String catUpper = o->category;
      catUpper.toUpperCase();
      gfx_->print(truncateText(catUpper, 9));

      gfx_->setTextColor(UiColors::MUTED);
      gfx_->setCursor(r.x + 216, r.y + 11);
      gfx_->printf("%d/%du", o->pickedQty, o->totalQty);

      gfx_->setTextColor(UiColors::CYAN);
      gfx_->setTextSize(2);
      gfx_->setCursor(r.x + 280, r.y + 7);
      gfx_->print(">");
    }

    // Visual right-edge scrollbar track & thumb
    constexpr int16_t trackX = 310;
    constexpr int16_t trackY = 32;
    constexpr int16_t trackW = 5;
    constexpr int16_t trackH = 96;
    gfx_->fillRoundRect(trackX, trackY, trackW, trackH, 2, UiColors::BORDER);
    if (list.size() > 3) {
      int16_t thumbH = max(static_cast<int16_t>(22),
                           static_cast<int16_t>((trackH * 3) / static_cast<int>(list.size())));
      int16_t travel = trackH - thumbH;
      int16_t thumbY = trackY + (maxOffset > 0 ? (travel * offset) / maxOffset : 0);
      gfx_->fillRoundRect(trackX, thumbY, trackW, thumbH, 2, UiColors::CYAN);
    } else {
      gfx_->fillRoundRect(trackX, trackY, trackW, trackH, 2, UiColors::CYAN_DARK);
    }
  }

  drawButton(RECT_Q_MODE.x, RECT_Q_MODE.y, RECT_Q_MODE.w, RECT_Q_MODE.h, UiColors::BORDER, "MODE", 1);
  drawButton(RECT_Q_PREV.x, RECT_Q_PREV.y, RECT_Q_PREV.w, RECT_Q_PREV.h, UiColors::BORDER, "^ UP", 1);
  drawButton(RECT_Q_NEXT.x, RECT_Q_NEXT.y, RECT_Q_NEXT.w, RECT_Q_NEXT.h, UiColors::BORDER, "v DN", 1);
  drawButton(RECT_Q_SYNC.x, RECT_Q_SYNC.y, RECT_Q_SYNC.w, RECT_Q_SYNC.h, UiColors::CYAN_DARK, "SYNC", 1);
}

void DisplayUI::renderBinGate(const AppState& state) {
  gfx_->fillRoundRect(6, 33, SCREEN_W - 12, 93, 6, UiColors::CARD);
  gfx_->drawRoundRect(6, 33, SCREEN_W - 12, 93, 6, categoryColor(state.activeOrderCategory));

  gfx_->setTextColor(UiColors::CYAN);
  gfx_->setTextSize(2);
  gfx_->setCursor(16, 42);
  gfx_->print(state.activeOrderNumber);

  gfx_->setTextColor(categoryColor(state.activeOrderCategory));
  gfx_->setTextSize(1);
  gfx_->setCursor(200, 46);
  String cat = state.activeOrderCategory;
  cat.toUpperCase();
  gfx_->print(truncateText(cat, 12));

  bool resuming = !state.activeOrderBinsCsv.isEmpty();
  gfx_->setTextColor(UiColors::TEXT);
  gfx_->setTextSize(2);
  gfx_->setCursor(16, 68);
  gfx_->print(resuming ? "SCAN ORDER BIN QR" : "SCAN PACKING BIN");

  gfx_->setTextColor(UiColors::MUTED);
  gfx_->setTextSize(1);
  gfx_->setCursor(16, 98);
  String sub = resuming
                   ? ("Existing: " + state.activeOrderBinsCsv)
                   : "Scan any free tote (PCK-BIN-001..020)";
  gfx_->print(truncateText(sub, 44));

  drawButton(RECT_BIN_SCAN.x, RECT_BIN_SCAN.y, RECT_BIN_SCAN.w, RECT_BIN_SCAN.h,
             UiColors::CYAN_DARK, "SCAN (~T.)", 2);
  drawButton(RECT_BIN_BACK.x, RECT_BIN_BACK.y, RECT_BIN_BACK.w, RECT_BIN_BACK.h,
             UiColors::BORDER, "BACK", 2);
}

void DisplayUI::renderPickRun(const AppState& state) {
  gfx_->fillRoundRect(6, 33, SCREEN_W - 12, 93, 6, UiColors::CARD);
  gfx_->drawRoundRect(6, 33, SCREEN_W - 12, 93, 6, categoryColor(state.activeOrderCategory));

  const PickTask* task = state.currentTask();
  if (!state.tasksLoadedForOrder || !task) {
    gfx_->setTextColor(UiColors::CYAN);
    gfx_->setTextSize(2);
    gfx_->setCursor(24, 62);
    gfx_->print("SYNCING ORDER...");
    gfx_->setTextColor(UiColors::MUTED);
    gfx_->setTextSize(1);
    gfx_->setCursor(24, 88);
    gfx_->print("Fetching walk-order lines from EduCloud");
  } else if (state.pickStage == PickStage::Location) {
    // Stage 1: Scan Storage Location Barcode
    gfx_->fillRoundRect(14, 39, 134, 18, 4, UiColors::CYAN_DARK);
    gfx_->setTextColor(UiColors::TEXT);
    gfx_->setTextSize(1);
    gfx_->setCursor(20, 44);
    gfx_->print("STEP 1: SCAN LOC");

    gfx_->setTextColor(UiColors::MUTED);
    gfx_->setCursor(160, 44);
    gfx_->print(truncateText("BIN " + state.activeOrderBinsCsv, 22));

    gfx_->setTextColor(UiColors::CYAN);
    gfx_->setTextSize(3);
    gfx_->setCursor(14, 63);
    gfx_->print(truncateText(task->location, 12));

    gfx_->setTextColor(UiColors::TEXT);
    gfx_->setTextSize(1);
    gfx_->setCursor(14, 96);
    gfx_->print(truncateText(task->name, 34));

    gfx_->setTextColor(UiColors::MUTED);
    gfx_->setCursor(14, 110);
    gfx_->printf("SKU: %s  |  QTY %d/%d", task->sku.c_str(), task->qtyPicked, task->qtyReq);
  } else {
    // Stage 2: Scan Physical Medicine Pack (GS1 DataMatrix or Plain SKU)
    gfx_->fillRoundRect(14, 39, 118, 18, 4, UiColors::GREEN);
    gfx_->setTextColor(UiColors::BG);
    gfx_->setTextSize(1);
    gfx_->setCursor(20, 44);
    gfx_->print("LOC OK " + truncateText(task->location, 10));

    gfx_->setTextColor(UiColors::CYAN);
    gfx_->setCursor(142, 44);
    gfx_->print("STEP 2: SCAN PACK");

    gfx_->setTextColor(UiColors::TEXT);
    gfx_->setTextSize(2);
    gfx_->setCursor(14, 63);
    gfx_->print(truncateText(task->name, 23));

    gfx_->setTextColor(UiColors::MUTED);
    gfx_->setTextSize(1);
    gfx_->setCursor(14, 92);
    gfx_->print("SKU/GS1: " + truncateText(task->sku, 16));

    gfx_->setTextColor(UiColors::TEXT);
    gfx_->setTextSize(2);
    gfx_->setCursor(208, 86);
    gfx_->printf("QTY %d/%d", task->qtyPicked, task->qtyReq);

    // Progress bar
    const int16_t barX = 14, barY = 112, barW = 292, barH = 7;
    gfx_->fillRoundRect(barX, barY, barW, barH, 3, UiColors::BG);
    if (task->qtyReq > 0 && task->qtyPicked > 0) {
      int16_t fillW = static_cast<int16_t>((static_cast<int32_t>(barW) * task->qtyPicked) / task->qtyReq);
      if (fillW > barW) fillW = barW;
      gfx_->fillRoundRect(barX, barY, fillW, barH, 3, UiColors::GREEN);
    }
  }

  drawButton(RECT_PICK_SCAN.x, RECT_PICK_SCAN.y, RECT_PICK_SCAN.w, RECT_PICK_SCAN.h,
             UiColors::CYAN_DARK, "SCAN", 2);
  drawButton(RECT_PICK_EMPTY.x, RECT_PICK_EMPTY.y, RECT_PICK_EMPTY.w, RECT_PICK_EMPTY.h,
             state.emptyConfirmArmed ? UiColors::RED : UiColors::AMBER_DARK,
             state.emptyConfirmArmed ? "CONFIRM?" : "EMPTY",
             state.emptyConfirmArmed ? 1 : 2);
  drawButton(RECT_PICK_STOP.x, RECT_PICK_STOP.y, RECT_PICK_STOP.w, RECT_PICK_STOP.h,
             UiColors::BORDER, "STOP", 2);
}

void DisplayUI::render(const AppState& state, uint32_t nowMs) {
  if (!gfx_) return;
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
      centerLabel = state.activeOrderNumber + " " +
                    String(state.currentTaskIndex + 1) + "/" +
                    String(max(1, static_cast<int>(state.tasks.size())));
      break;
  }

  drawHeader(state, nowMs, centerLabel);

  switch (state.screen) {
    case ScreenMode::Login:      renderLogin(state); break;
    case ScreenMode::ModeSelect: renderModeSelect(state); break;
    case ScreenMode::OrderQueue: renderOrderQueue(state); break;
    case ScreenMode::BinGate:    renderBinGate(state); break;
    case ScreenMode::PickRun:    renderPickRun(state); break;
  }

  // Feedback Banner Overlay
  if (state.feedback.active && nowMs < state.feedback.expiresAtMs) {
    gfx_->fillRoundRect(12, 46, SCREEN_W - 24, 68, 6, state.feedback.bgColor);
    gfx_->drawRoundRect(12, 46, SCREEN_W - 24, 68, 6, UiColors::TEXT);
    gfx_->setTextColor(UiColors::TEXT);
    gfx_->setTextSize(2);
    gfx_->setCursor(22, 57);
    gfx_->print(truncateText(state.feedback.title, 22));
    gfx_->setTextSize(1);
    gfx_->setCursor(22, 86);
    gfx_->print(truncateText(state.feedback.detail, 42));
  }
}
