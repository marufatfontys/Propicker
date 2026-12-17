class Gs1PackData {
  const Gs1PackData({
    required this.gtin,
    required this.batch,
    required this.expiry,
    required this.serial,
  });

  final String gtin;
  final String batch;
  final String expiry;
  final String serial;
}

abstract final class Gs1Parser {
  static const String _gs = '\x1D';
  static const Map<String, int> _fixedAis = {
    '01': 14,
    '11': 6,
    '12': 6,
    '13': 6,
    '15': 6,
    '17': 6,
  };
  static const Map<String, int> _variableAis = {'10': 20, '21': 20};

  static bool looksLikeGs1(String raw) {
    final s = raw.trim().replaceFirst(
      RegExp(r'^\](d2|q3|c1)', caseSensitive: false),
      '',
    );
    if (RegExp(r'^\(01\)\d{14}').hasMatch(s)) return true;
    return RegExp(r'^01\d{14}').hasMatch(s);
  }

  static bool isExpired(String isoDate) {
    if (isoDate.length < 10) return false;
    final parts = isoDate.substring(0, 10).split('-');
    if (parts.length != 3) return false;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return DateTime(y, m, d).isBefore(today);
  }

  static String? _normalizeExpiry(String yymmdd) {
    final m = RegExp(r'^(\d{2})(\d{2})(\d{2})$').firstMatch(yymmdd);
    if (m == null) return null;
    final yy = int.parse(m.group(1)!);
    final mm = int.parse(m.group(2)!);
    final dd = int.parse(m.group(3)!);
    if (mm < 1 || mm > 12) return null;
    final year = 2000 + yy;
    final lastDay = DateTime(year, mm + 1, 0).day;
    final resolvedDay = dd == 0 ? lastDay : dd;
    if (resolvedDay < 1 || resolvedDay > lastDay) return null;
    return '$year-${mm.toString().padLeft(2, '0')}-${resolvedDay.toString().padLeft(2, '0')}';
  }

  static int _findNextAi(String s, int from, int maxLen, String currentAi) {
    if (currentAi == '21') return s.length;
    final targetAi = currentAi == '10' ? '21' : '10';
    final limit = (from + maxLen < s.length - 2) ? from + maxLen : s.length - 2;
    for (var p = from + 1; p <= limit; p++) {
      if (s.substring(p, p + 2) == targetAi) return p;
    }
    return s.length;
  }

  static Gs1PackData? parse(String raw) {
    var s = raw
        .trim()
        .replaceFirst(RegExp(r'^\](d2|q3|c1)', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'\s+'), '');
    if (s.startsWith('(01)')) {
      final matches = RegExp(r'\((\d{2})\)([^(]+)').allMatches(s).toList();
      if (matches.isEmpty) return null;
      final buf = StringBuffer();
      for (var idx = 0; idx < matches.length; idx++) {
        final ai = matches[idx].group(1)!;
        final val = matches[idx].group(2)!;
        buf.write(ai);
        buf.write(val);
        if (_variableAis.containsKey(ai) && idx < matches.length - 1) {
          buf.write(_gs);
        }
      }
      s = buf.toString();
    }
    if (!RegExp(r'^01\d{14}').hasMatch(s)) return null;

    final fields = <String, String>{};
    var i = 0;
    while (i + 2 <= s.length) {
      final ai = s.substring(i, i + 2);
      if (!RegExp(r'^\d{2}$').hasMatch(ai)) return null;
      i += 2;
      final fixedLen = _fixedAis[ai];
      if (fixedLen != null) {
        if (i + fixedLen > s.length) return null;
        fields[ai] = s.substring(i, i + fixedLen);
        i += fixedLen;
      } else {
        final gsPos = s.indexOf(_gs, i);
        if (gsPos != -1) {
          fields[ai] = s.substring(i, gsPos);
          i = gsPos + 1;
        } else {
          final end = _findNextAi(s, i, _variableAis[ai] ?? 20, ai);
          fields[ai] = s.substring(i, end);
          i = end;
        }
      }
    }

    final gtin = fields['01'] ?? '';
    final expRaw = fields['17'] ?? '';
    final batch = fields['10'] ?? '';
    final serial = fields['21'] ?? '';
    if (!RegExp(r'^\d{14}$').hasMatch(gtin) || batch.isEmpty || serial.isEmpty) {
      return null;
    }
    final expiry = _normalizeExpiry(expRaw);
    if (expiry == null) return null;

    return Gs1PackData(
      gtin: gtin,
      batch: batch,
      expiry: expiry,
      serial: serial,
    );
  }
}
