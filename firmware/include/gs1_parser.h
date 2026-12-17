#pragma once

#include <Arduino.h>

struct Gs1Pack {
  bool valid = false;
  String gtin;    // AI 01 (14 digits)
  String expiry;  // AI 17 normalized YYYY-MM-DD
  String batch;   // AI 10
  String serial;  // AI 21
};

namespace Gs1Parser {

inline bool isAllDigits(const String& s, size_t start, size_t len) {
  if (start + len > s.length()) return false;
  for (size_t i = 0; i < len; ++i) {
    char c = s.charAt(start + i);
    if (c < '0' || c > '9') return false;
  }
  return true;
}

inline String stripAimPrefix(const String& raw) {
  String s = raw;
  s.trim();
  if (s.length() >= 3 && s.charAt(0) == ']') {
    char c1 = s.charAt(1);
    char c2 = s.charAt(2);
    if (((c1 == 'd' || c1 == 'D') && c2 == '2') ||
        ((c1 == 'Q' || c1 == 'q') && c2 == '3') ||
        ((c1 == 'C' || c1 == 'c') && c2 == '1')) {
      return s.substring(3);
    }
  }
  return s;
}

inline bool looksLikeGs1(const String& raw) {
  String s = stripAimPrefix(raw);
  if (s.startsWith("(01)") && isAllDigits(s, 4, 14)) return true;
  return s.length() >= 16 && s.startsWith("01") && isAllDigits(s, 2, 14);
}

inline int daysInMonth(int year, int month) {
  static const int kDays[12] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
  if (month < 1 || month > 12) return 30;
  int d = kDays[month - 1];
  if (month == 2 && ((year % 4 == 0 && year % 100 != 0) || (year % 400 == 0))) {
    d = 29;
  }
  return d;
}

inline String normalizeExpiry(const String& yymmdd) {
  if (yymmdd.length() != 6 || !isAllDigits(yymmdd, 0, 6)) return "";
  int yy = yymmdd.substring(0, 2).toInt();
  int mm = yymmdd.substring(2, 4).toInt();
  int dd = yymmdd.substring(4, 6).toInt();
  if (mm < 1 || mm > 12) return "";
  int year = 2000 + yy;
  int maxDay = daysInMonth(year, mm);
  int resolvedDay = (dd == 0) ? maxDay : dd;
  if (resolvedDay < 1 || resolvedDay > maxDay) return "";
  char buf[16];
  snprintf(buf, sizeof(buf), "%04d-%02d-%02d", year, mm, resolvedDay);
  return String(buf);
}

inline int findNextVariableAi(const String& s, int from, int maxLen, const String& currentAi) {
  if (currentAi == "21") {
    return static_cast<int>(s.length());
  }
  int limit = min(from + maxLen, static_cast<int>(s.length()) - 2);
  const String targetAi = (currentAi == "10") ? "21" : "10";
  for (int p = from + 1; p <= limit; ++p) {
    if (s.substring(p, p + 2) == targetAi) {
      return p;
    }
  }
  return static_cast<int>(s.length());
}

inline Gs1Pack parse(const String& raw) {
  Gs1Pack out;
  String s = stripAimPrefix(raw);
  // Strip spaces/newlines while preserving 0x1D (GS / FNC1)
  String cleaned;
  cleaned.reserve(s.length());
  for (size_t i = 0; i < s.length(); ++i) {
    char c = s.charAt(i);
    if (c == ' ' || c == '\t' || c == '\r' || c == '\n') continue;
    cleaned += c;
  }
  s = cleaned;

  // Normalize parenthesized human-readable GS1 e.g. (01)...(17)...(10)...(21)...
  if (s.startsWith("(01)")) {
    String norm;
    norm.reserve(s.length() + 4);
    int pos = 0;
    while (pos < static_cast<int>(s.length())) {
      if (s.charAt(pos) == '(') {
        int close = s.indexOf(')', pos + 1);
        if (close < 0) return out;
        String ai = s.substring(pos + 1, close);
        int nextOpen = s.indexOf('(', close + 1);
        String val = (nextOpen < 0) ? s.substring(close + 1) : s.substring(close + 1, nextOpen);
        norm += ai;
        norm += val;
        if ((ai == "10" || ai == "21") && nextOpen >= 0) {
          norm += static_cast<char>(0x1D);
        }
        pos = (nextOpen < 0) ? static_cast<int>(s.length()) : nextOpen;
      } else {
        return out;
      }
    }
    s = norm;
  }

  if (s.length() < 16 || !s.startsWith("01") || !isAllDigits(s, 2, 14)) {
    return out;
  }

  String ai01, ai17, ai10, ai21;
  int i = 0;
  const int len = static_cast<int>(s.length());
  while (i + 2 <= len) {
    String ai = s.substring(i, i + 2);
    if (!isAllDigits(ai, 0, 2)) return out;
    i += 2;

    int fixedLen = -1;
    if (ai == "01") fixedLen = 14;
    else if (ai == "11" || ai == "12" || ai == "13" || ai == "15" || ai == "17") fixedLen = 6;

    String val;
    if (fixedLen > 0) {
      if (i + fixedLen > len) return out;
      val = s.substring(i, i + fixedLen);
      i += fixedLen;
    } else {
      int gsPos = s.indexOf(static_cast<char>(0x1D), i);
      if (gsPos >= 0) {
        val = s.substring(i, gsPos);
        i = gsPos + 1;
      } else {
        int end = findNextVariableAi(s, i, 20, ai);
        val = s.substring(i, end);
        i = end;
      }
    }

    if (ai == "01") ai01 = val;
    else if (ai == "17") ai17 = val;
    else if (ai == "10") ai10 = val;
    else if (ai == "21") ai21 = val;
  }

  if (ai01.length() != 14 || ai17.isEmpty() || ai10.isEmpty() || ai21.isEmpty()) {
    return out;
  }
  String expIso = normalizeExpiry(ai17);
  if (expIso.isEmpty()) return out;

  out.valid = true;
  out.gtin = ai01;
  out.expiry = expIso;
  out.batch = ai10;
  out.serial = ai21;
  return out;
}

inline bool isExpired(const String& expiryIso, const String& todayIso) {
  if (expiryIso.length() < 10 || todayIso.length() < 10) return false;
  return expiryIso.substring(0, 10) < todayIso.substring(0, 10);
}

}  // namespace Gs1Parser
