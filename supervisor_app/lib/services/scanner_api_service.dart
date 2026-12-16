import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/picker_models.dart';

class ScannerApiException implements Exception {
  ScannerApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ScannerApiService {
  ScannerApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const Duration _timeout = Duration(milliseconds: 3500);

  /// When hosted on Fontys EduCloud / Cloudflare Tunnel (HTTPS or port 8000),
  /// default to the same origin so there are zero mixed-content or CORS issues.
  static String defaultBaseUrl() {
    if (kIsWeb) {
      final base = Uri.base;
      final isHttpScheme = base.scheme == 'http' || base.scheme == 'https';
      final isLocalHost =
          base.host == 'localhost' || base.host == '127.0.0.1';
      if (isHttpScheme &&
          (base.scheme == 'https' || !isLocalHost || base.port == 8000)) {
        return base.origin;
      }
    }
    return 'http://192.168.4.1';
  }

  static String normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'http://192.168.4.1';
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Future<ScannerState> fetchState(String baseUrl) async {
    final epochSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final uri = Uri.parse('${normalizeBaseUrl(baseUrl)}/api/state?ts=$epochSec');
    final response = await _client.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw ScannerApiException(
        'GET /api/state failed with HTTP ${response.statusCode}',
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw ScannerApiException('Unexpected JSON payload from /api/state');
    }
    return ScannerState.fromJson(decoded);
  }

  Future<void> pushTasks(String baseUrl, List<PickTask> tasks) async {
    final uri = Uri.parse('${normalizeBaseUrl(baseUrl)}/api/tasks');
    final body = PickTask.toPipePayload(tasks);
    final response = await _client
        .post(
          uri,
          headers: const {'Content-Type': 'text/plain; charset=utf-8'},
          body: body,
        )
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw ScannerApiException(
        'POST /api/tasks failed with HTTP ${response.statusCode}',
      );
    }
  }

  Future<void> resetWave(String baseUrl) async {
    final uri = Uri.parse('${normalizeBaseUrl(baseUrl)}/api/reset');
    final response = await _client.post(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw ScannerApiException(
        'POST /api/reset failed with HTTP ${response.statusCode}',
      );
    }
  }

  Future<void> clearLogs(String baseUrl) async {
    final uri = Uri.parse('${normalizeBaseUrl(baseUrl)}/api/clear_logs');
    final response = await _client.post(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw ScannerApiException(
        'POST /api/clear_logs failed with HTTP ${response.statusCode}',
      );
    }
  }

  void dispose() {
    _client.close();
  }
}
