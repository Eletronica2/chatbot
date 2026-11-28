import 'dart:convert';
import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;

import 'auth_service.dart';
import 'api_config.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  /// Mensagem amigável (sem prefixo técnico / JSON cru).
  String get userMessage {
    final raw = message.trim();
    if (raw.isEmpty) {
      return statusCode == null
          ? 'Não foi possível concluir a operação.'
          : 'Não foi possível concluir a operação (código $statusCode).';
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String && detail.trim().isNotEmpty) return detail.trim();
        if (detail is Map && detail['message'] != null) {
          return detail['message'].toString();
        }
      }
    } catch (_) {}
    if (raw.startsWith('{') || raw.startsWith('ApiException')) {
      return statusCode == null
          ? 'Não foi possível concluir a operação.'
          : 'Não foi possível concluir a operação (código $statusCode).';
    }
    return raw;
  }

  @override
  String toString() => userMessage;
}

class ApiClient {
  ApiClient({http.Client? httpClient}) : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  Future<dynamic> get(String path) async {
    final uri = Uri.parse('$apiBaseUrl$path');
    final response = await _httpClient.get(uri, headers: _headers());
    return _handleResponse(response);
  }

  Future<http.Response> postMultipart(
    String path, {
    required Map<String, String> fields,
    required List<http.MultipartFile> files,
  }) async {
    final uri = Uri.parse('$apiBaseUrl$path');
    final request = http.MultipartRequest('POST', uri);
    request.fields.addAll(fields);
    request.files.addAll(files);
    final token = authService.accessToken;
    final tenantId = authService.tenantId;
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (tenantId != null && tenantId.isNotEmpty) {
      request.headers['x-tenant-id'] = tenantId;
    }
    final streamed = await _httpClient.send(request);
    return http.Response.fromStream(streamed);
  }

  Future<http.Response> getRaw(String path) async {
    final uri = Uri.parse('$apiBaseUrl$path');
    return _httpClient.get(uri, headers: _headers());
  }

  Future<dynamic> post(String path, {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$apiBaseUrl$path');
    debugPrint('API_CLIENT: POST to $uri');
    final headers = _headers();
    debugPrint('API_CLIENT: POST to $uri. Headers: ${headers.keys.toList()}');
    final response = await _httpClient.post(
      uri,
      headers: headers,
      body: jsonEncode(body ?? {}),
    );
    debugPrint('API_CLIENT: Response status: ${response.statusCode}');
    return _handleResponse(response);
  }

  Future<dynamic> patch(String path, {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$apiBaseUrl$path');
    final response = await _httpClient.patch(
      uri,
      headers: _headers(),
      body: jsonEncode(body ?? {}),
    );
    return _handleResponse(response);
  }

  Future<dynamic> put(String path, {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$apiBaseUrl$path');
    final response = await _httpClient.put(
      uri,
      headers: _headers(),
      body: jsonEncode(body ?? {}),
    );
    return _handleResponse(response);
  }

  Future<void> delete(String path) async {
    final uri = Uri.parse('$apiBaseUrl$path');
    final response = await _httpClient.delete(uri, headers: _headers());
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    throw ApiException(response.body, statusCode: response.statusCode);
  }

  Map<String, String> _headers() {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = authService.accessToken;
    final tenantId = authService.tenantId;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    if (tenantId != null && tenantId.isNotEmpty) {
      headers['x-tenant-id'] = tenantId;
    }
    return headers;
  }

  dynamic _handleResponse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return null;
      return jsonDecode(response.body);
    }
    throw ApiException(response.body, statusCode: response.statusCode);
  }
}

final apiClient = ApiClient();

