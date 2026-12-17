#pragma once

#include <Arduino.h>

// ============================================================================
// LilyGO T-Display-S3 Touch Hardware Pinout
// ============================================================================
constexpr uint8_t PIN_POWER_ON = 15;   // Must be driven HIGH at boot for battery/power-bank operation
constexpr uint8_t PIN_LCD_BL   = 38;   // PWM backlight pin
constexpr uint8_t BTN_RIGHT    = 14;   // Physical backup scan trigger button (active LOW)

// 1.9" 170x320 ST7789 8-bit parallel LCD (Arduino_GFX_Library)
constexpr int8_t LCD_DC  = 7;
constexpr int8_t LCD_CS  = 6;
constexpr int8_t LCD_WR  = 8;
constexpr int8_t LCD_RD  = 9;
constexpr int8_t LCD_RST = 5;

constexpr int8_t LCD_D0 = 39;
constexpr int8_t LCD_D1 = 40;
constexpr int8_t LCD_D2 = 41;
constexpr int8_t LCD_D3 = 42;
constexpr int8_t LCD_D4 = 45;
constexpr int8_t LCD_D5 = 46;
constexpr int8_t LCD_D6 = 47;
constexpr int8_t LCD_D7 = 48;

constexpr int16_t LCD_WIDTH_RAW   = 170;
constexpr int16_t LCD_HEIGHT_RAW  = 320;
constexpr uint8_t LCD_ROTATION    = 1;   // Landscape (320x170)
constexpr uint8_t LCD_COL_OFFSET1 = 35;
constexpr uint8_t LCD_ROW_OFFSET1 = 0;
constexpr uint8_t LCD_COL_OFFSET2 = 35;
constexpr uint8_t LCD_ROW_OFFSET2 = 0;

constexpr int16_t SCREEN_W = 320;
constexpr int16_t SCREEN_H = 170;

// Capacitive Touch Controller: CST816S/T (I2C 0x15)
constexpr uint8_t TOUCH_I2C_ADDR = 0x15;
constexpr int8_t  TOUCH_SDA      = 18;
constexpr int8_t  TOUCH_SCL      = 17;
constexpr int8_t  TOUCH_INT      = 16;
constexpr int8_t  TOUCH_RST      = 21;

// Flip these to 1 if a specific display revision mirrors touch coordinates
#ifndef TOUCH_INVERT_X
#define TOUCH_INVERT_X 0
#endif
#ifndef TOUCH_INVERT_Y
#define TOUCH_INVERT_Y 0
#endif

// Barcode Scanner UART1: MH-ET LIVE Barcode Scanner V3.0 (GM65 engine, 9600 8N1)
constexpr int8_t   SCANNER_RX          = 44;  // Connects to scanner S-TX
constexpr int8_t   SCANNER_TX          = 43;  // Connects to scanner S-RX
constexpr uint32_t SCANNER_BAUD        = 9600;
constexpr char     SCANNER_TRIGGER[]   = "~T.";

// ============================================================================
// Backlight PWM & Idle Dimming
// ============================================================================
constexpr uint32_t BL_PWM_FREQ           = 25000;  // 25 kHz flicker-free PWM
constexpr uint8_t  BL_PWM_RES            = 8;
constexpr uint8_t  BL_PWM_LEGACY_CHANNEL = 0;
constexpr uint8_t  BL_PRESETS[]          = {100, 65, 35};
constexpr size_t   BL_PRESET_COUNT       = sizeof(BL_PRESETS) / sizeof(BL_PRESETS[0]);
constexpr uint8_t  BL_IDLE_DIM_PERCENT   = 10;
constexpr uint32_t IDLE_DIM_TIMEOUT_MS   = 20000;

// ============================================================================
// Dual-Mode Wi-Fi (WIFI_AP_STA)
// ============================================================================
constexpr char AP_SSID[] = "ProGlove-Picker";
constexpr char AP_PASS[] = "pick1234";

// Optional STA credentials & Fontys EduCloud / Cloudflare Tunnel defaults
// Can be left blank here and configured anytime at http://192.168.4.1/ (or USB Serial CFG|ssid|pass|url)
constexpr char STA_SSID[]           = "";
constexpr char STA_PASS[]           = "";
constexpr char DEFAULT_CLOUD_URL[]  = "https://assist-jvc-feof-jumping.trycloudflare.com";
constexpr char DEFAULT_DEVICE_KEY[] = "";  // Optional X-Device-Key matching server/.env

// ============================================================================
// Timing, Debounce & Offline-First Storage Constants
// ============================================================================
constexpr uint32_t SCAN_DUPLICATE_COOLDOWN_MS = 2000;  // Prevents double reads in GM65 Auto-Sensing mode
constexpr uint32_t SCAN_FRAME_IDLE_MS         = 60;    // Completes UART barcode if scanner omits CR/LF
constexpr uint32_t SYNC_LINK_TIMEOUT_MS       = 10000; // Marks OFFLINE(N) after 10s without cloud/supervisor sync
constexpr uint32_t CLOUD_SYNC_INTERVAL_MS     = 3000;  // Periodic HTTPS heartbeat/sync interval when STA is online
constexpr uint32_t CLOUD_HTTP_TIMEOUT_MS      = 3500;
constexpr uint32_t FEEDBACK_BANNER_MS         = 2200;
constexpr uint32_t BTN_DEBOUNCE_MS            = 220;
constexpr uint32_t TOUCH_DEBOUNCE_MS          = 140;

constexpr size_t MAX_TASKS         = 40;
constexpr size_t MAX_EVENTS_LOGGED = 200;

constexpr char PATH_TASKS_FILE[]       = "/tasks.txt";
constexpr char PATH_ORDERS_FILE[]      = "/orders.txt";
constexpr char PATH_EMPLOYEES_FILE[]   = "/employees.txt";
constexpr char PATH_BINS_FILE[]        = "/bins.txt";
constexpr char PATH_EVENTS_FILE[]      = "/events.jsonl";
constexpr char PATH_CLOUD_QUEUE_FILE[] = "/cloud_queue.jsonl";
constexpr char PATH_META_FILE[]        = "/meta.txt";
constexpr char PATH_CLOUD_CFG_FILE[]   = "/cloud.cfg";

constexpr uint32_t EMPTY_CONFIRM_WINDOW_MS = 4000;
constexpr uint32_t ORDER_DONE_BANNER_MS    = 2400;
