#pragma once

#include <Arduino.h>
#include <Arduino_GFX_Library.h>

#include "models.h"

enum class UiAction {
  None,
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
  QueueRow0,
  QueueRow1,
  QueueRow2,
  Empty,
  StopOrder,
};

namespace UiColors {
constexpr uint16_t BG         = 0x08A5;  // #0F172A
constexpr uint16_t CARD       = 0x1947;  // #1E293B
constexpr uint16_t BORDER     = 0x320A;  // #334155
constexpr uint16_t CYAN       = 0x3DFF;  // #38BDF8
constexpr uint16_t CYAN_DARK  = 0x0438;  // #0284C7
constexpr uint16_t TEXT       = 0xFFFF;  // #FFFFFF
constexpr uint16_t MUTED      = 0x9517;  // #94A3B8
constexpr uint16_t GREEN      = 0x262B;  // #22C55E
constexpr uint16_t AMBER      = 0xF4E1;  // #F59E0B
constexpr uint16_t AMBER_DARK = 0xB281;  // #B45309
constexpr uint16_t RED        = 0xEA28;  // #EF4444
constexpr uint16_t BLUE_DARK  = 0x1A52;  // #1E40AF
}  // namespace UiColors

class DisplayUI {
 public:
  bool begin(uint32_t nowMs);
  void render(const AppState& state, uint32_t nowMs);
  void updateIdleDim(uint32_t nowMs);

  bool markActivityAndWake(uint32_t nowMs);
  void cycleBrightness(uint32_t nowMs);
  UiAction hitTest(int16_t x, int16_t y, ScreenMode screen) const;

  uint8_t activeBrightnessPercent() const;
  bool isDimmed() const { return dimmed_; }

 private:
  void applyBacklightPercent(uint8_t percent);
  String truncateText(const String& text, size_t maxChars) const;
  uint16_t categoryColor(const String& category) const;
  void drawHeader(const AppState& state, uint32_t nowMs, const String& centerLabel);
  void drawButton(int16_t x, int16_t y, int16_t w, int16_t h, uint16_t bg, const char* label, uint8_t textSize = 2);

  void renderLogin(const AppState& state);
  void renderModeSelect(const AppState& state);
  void renderOrderQueue(const AppState& state);
  void renderBinGate(const AppState& state);
  void renderPickRun(const AppState& state);

  Arduino_DataBus* bus_ = nullptr;
  Arduino_GFX* gfx_ = nullptr;

  size_t brightnessIdx_ = 0;
  bool dimmed_ = false;
  uint32_t lastActivityMs_ = 0;
};
