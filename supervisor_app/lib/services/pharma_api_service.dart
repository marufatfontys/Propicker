import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/pharma_models.dart';

class ApiActionResult {
  const ApiActionResult({required this.ok, this.message = '', this.data});
  final bool ok;
  final String message;
  final Map<String, dynamic>? data;
}

class PharmaApiService {
  PharmaApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const Duration _timeout = Duration(milliseconds: 4000);

  static String defaultBaseUrl() {
    if (kIsWeb) {
      final base = Uri.base;
      final isHttp = base.scheme == 'http' || base.scheme == 'https';
      final isLocal = base.host == 'localhost' || base.host == '127.0.0.1';
      if (isHttp && (base.scheme == 'https' || !isLocal || base.port == 8000)) {
        return base.origin;
      }
    }
    return 'http://localhost:8000';
  }

  static String normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return defaultBaseUrl();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Future<MonitorSnapshot> fetchMonitor(String baseUrl, {String? mode}) async {
    final base = normalizeBaseUrl(baseUrl);
    final query = mode != null ? '?mode=$mode' : '';
    final uri = Uri.parse('$base/api/monitor$query');
    final resp = await _client.get(uri).timeout(_timeout);
    if (resp.statusCode != 200) {
      throw Exception('GET /api/monitor returned HTTP ${resp.statusCode}');
    }
    return MonitorSnapshot.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<PickRunState> fetchPickRun(String baseUrl, int orderId) async {
    final uri = Uri.parse('${normalizeBaseUrl(baseUrl)}/api/orders/$orderId/pick-run');
    final resp = await _client.get(uri).timeout(_timeout);
    if (resp.statusCode != 200) {
      throw Exception('GET pick-run returned HTTP ${resp.statusCode}');
    }
    return PickRunState.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<ApiActionResult> assignBin(String baseUrl, int orderId, String binCode) async {
    return _postJson(
      '${normalizeBaseUrl(baseUrl)}/api/orders/$orderId/assign-bin',
      {'binCode': binCode, 'picker': 'Supervisor Web'},
    );
  }

  Future<ApiActionResult> addBin(String baseUrl, int orderId, String binCode) async {
    return _postJson(
      '${normalizeBaseUrl(baseUrl)}/api/orders/$orderId/add-bin',
      {'binCode': binCode},
    );
  }

  Future<ApiActionResult> stopPicking(String baseUrl, int orderId) async {
    return _postJson('${normalizeBaseUrl(baseUrl)}/api/orders/$orderId/stop', {});
  }

  Future<ApiActionResult> confirmPick(
    String baseUrl, {
    required int taskId,
    required String scannedLocation,
    required String scannedSku,
    String? gtin,
    String? batch,
    String? expiry,
    String? serial,
  }) async {
    return _postJson(
      '${normalizeBaseUrl(baseUrl)}/api/tasks/$taskId/confirm-pick',
      {
        'scannedLocation': scannedLocation,
        'scannedSku': scannedSku,
        'gtin': ?gtin,
        'batch': ?batch,
        'expiry': ?expiry,
        'serial': ?serial,
        'picker': 'Supervisor Web',
      },
    );
  }

  Future<ApiActionResult> skipTask(String baseUrl, int taskId) async {
    return _postJson(
      '${normalizeBaseUrl(baseUrl)}/api/tasks/$taskId/skip',
      {'picker': 'Supervisor Web'},
    );
  }

  Future<ApiActionResult> restockProduct(String baseUrl, int productId, int delta) async {
    return _postJson(
      '${normalizeBaseUrl(baseUrl)}/api/inventory/$productId/restock',
      {'delta': delta},
    );
  }

  Future<ApiActionResult> releaseBin(String baseUrl, String qrCode) async {
    return _postJson('${normalizeBaseUrl(baseUrl)}/api/bins/$qrCode/release', {});
  }

  Future<ApiActionResult> clearLogs(String baseUrl) async {
    return _postJson('${normalizeBaseUrl(baseUrl)}/api/clear_logs', {});
  }

  Future<ApiActionResult> _postJson(String url, Map<String, dynamic> body) async {
    final resp = await _client
        .post(
          Uri.parse(url),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(_timeout);
    final map = jsonDecode(resp.body) as Map<String, dynamic>;
    final ok = (map['ok'] as bool?) ?? (resp.statusCode == 200);
    return ApiActionResult(
      ok: ok,
      message: (map['error'] as String?) ?? '',
      data: map,
    );
  }

  void dispose() => _client.close();
}
