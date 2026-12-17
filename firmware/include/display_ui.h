#pragma once

#include <Arduino.h>
#include <U8g2lib.h>
#include <Arduino_GFX_Library.h>

#include "models.h"

enum class UiAction : int {
  None = 0,
  Brightness,
  Scan,
  ModeAmbient,
  ModeCool,
  Logout,
  SyncNow,
  BackToMode,
  BackToQueue,
  QueuePrev,
  QueueNext,
  Empty,
  StopOrder,
};

namespace UiColors {
constexpr uint16_t BG           = 0x08A5;  // #0F172A
constexpr uint16_t CARD         = 0x1947;  // #1E293B
constexpr uint16_t CARD_PRESSED = 0x29EA;  // #2A3A52 (tactile highlight)
constexpr uint16_t BORDER       = 0x320A;  // #334155
constexpr uint16_t CYAN         = 0x3DFF;  // #38BDF8
constexpr uint16_t CYAN_DARK    = 0x0438;  // #0284C7
constexpr uint16_t CYAN_BRIGHT  = 0x055F;  // Pressed cyan button
constexpr uint16_t TEXT         = 0xFFFF;  // #FFFFFF
constexpr uint16_t MUTED        = 0x9517;  // #94A3B8
constexpr uint16_t GREEN        = 0x262B;  // #22C55E
constexpr uint16_t AMBER        = 0xF4E1;  // #F59E0B
constexpr uint16_t AMBER_DARK   = 0xB281;  // #B45309
constexpr uint16_t RED          = 0xEA28;  // #EF4444
constexpr uint16_t BLUE_DARK    = 0x1A52;  // #1E40AF
}  // namespace UiColors

class DisplayUI {
 public:
  static constexpr int16_t ORDER_VIEWPORT_TOP    = 30;
  static constexpr int16_t ORDER_VIEWPORT_BOTTOM = 129;
  static constexpr int16_t ORDER_LIST_START_Y    = 32;
  static constexpr int16_t ORDER_ROW_H           = 30;
  static constexpr float   ORDER_ROW_PITCH       = 34.0f;

  bool begin(uint32_t nowMs);

  // Renders state into the offscreen canvas (starting a smooth slide transition if screen changed)
  void render(const AppState& state, uint32_t nowMs);
  // Advances 60 FPS screen-slide transitions and smooth backlight fading
  bool tick(uint32_t nowMs);

  void updateIdleDim(uint32_t nowMs);
  bool markActivityAndWake(uint32_t nowMs);
  void cycleBrightness(uint32_t nowMs);

  UiAction hitTest(int16_t x, int16_t y, ScreenMode screen) const;
  // Returns the exact scrolled order index inside ordersForActiveMode(), or -1 if outside list
  int hitTestOrderIndex(int16_t x, int16_t y, const AppState& state) const;
  float maxOrderScrollPx(const AppState& state) const;

  uint8_t activeBrightnessPercent() const;
  bool isDimmed() const { return dimmed_; }
  bool isAnimating() const { return slideActive_; }

 private:
  void setTargetBacklightPercent(uint8_t percent, bool immediate = false);
  void applyRawDuty(uint8_t duty);
  int screenDepth(ScreenMode s) const;

  String truncateToWidth(const String& text, const uint8_t* font, int16_t maxPx) const;
  uint16_t categoryColor(const String& category) const;
  void drawText(int16_t x, int16_t baseY, const uint8_t* font, uint16_t color, const String& text);
  void drawRightText(int16_t rightX, int16_t baseY, const uint8_t* font, uint16_t color, const String& text);
  void drawCenteredText(int16_t rx, int16_t ry, int16_t rw, int16_t rh,
                        const uint8_t* font, uint16_t color, const String& text);
  void drawHeader(const AppState& state, uint32_t nowMs, const String& centerLabel);
  void drawButton(int16_t x, int16_t y, int16_t w, int16_t h,
                  uint16_t bg, const char* label, const uint8_t* font, bool pressed);
  void renderFrameToCanvas(const AppState& state, uint32_t nowMs);
  void compositeSlideFrame(uint32_t nowMs);

  void renderLogin(const AppState& state);
  void renderModeSelect(const AppState& state);
  void renderOrderQueue(const AppState& state);
  void renderBinGate(const AppState& state);
  void renderPickRun(const AppState& state);

  Arduino_DataBus* bus_    = nullptr;
  Arduino_GFX*     panel_  = nullptr;
  Arduino_Canvas*  canvas_ = nullptr;
  Arduino_GFX*     gfx_    = nullptr;

  // Offscreen PSRAM snapshots for 60 FPS horizontal screen transitions
  uint16_t* prevFb_ = nullptr;
  uint16_t* nextFb_ = nullptr;
  bool hasRenderedOnce_ = false;
  ScreenMode lastScreen_ = ScreenMode::Login;
  bool slideActive_ = false;
  int slideDir_ = 1;
  uint32_t slideStartMs_ = 0;
  uint32_t slideDurationMs_ = 220;
  uint32_t lastAnimFrameMs_ = 0;

  // Smooth flicker-free backlight controller
  size_t brightnessIdx_ = 0;
  bool dimmed_ = false;
  uint32_t lastActivityMs_ = 0;
  float currentBlDuty_ = 255.0f;
  float targetBlDuty_  = 255.0f;
  uint32_t lastBlStepMs_ = 0;
};
