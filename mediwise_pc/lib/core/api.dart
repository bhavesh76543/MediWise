import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class LocalApi {
  LocalApi({String? baseUrl}) : baseUrl = baseUrl ?? 'http://127.0.0.1:8001';
  final String baseUrl;
  final http.Client _client = http.Client();

  void close() => _client.close();

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);
  Future<Json> post(String path, Json body) async =>
      Json.from(await _send('POST', path, body: body) as Map);
  Future<Json> put(String path, Json body) async =>
      Json.from(await _send('PUT', path, body: body) as Map);
  Future<Json> delete(String path) async =>
      Json.from(await _send('DELETE', path) as Map);

  Future<dynamic> _send(String method, String path, {Json? body,
      Map<String, String>? query}) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final request = http.Request(method, uri);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      final response = await http.Response.fromStream(
          await _client.send(request).timeout(const Duration(seconds: 20)));
      final parsed = jsonDecode(response.body);
      if (response.statusCode >= 400) {
        throw ApiException(response.statusCode, _message(parsed));
      }
      return _normalize(parsed);
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException(0, 'Local backend unavailable: $error');
    }
  }

  String _message(dynamic parsed) {
    if (parsed is Map) {
      final detail = parsed['detail'];
      if (detail is String) return detail;
      if (detail is List) return detail.map((e) => e['msg'] ?? e.toString()).join('; ');
    }
    return parsed.toString();
  }

  dynamic _normalize(dynamic value) {
    if (value is List) return value.map(_normalize).toList();
    if (value is Map) {
      final result = <String, dynamic>{};
      for (final entry in value.entries) {
        final key = entry.key.toString();
        final raw = _normalize(entry.value);
        result[key] = {'mrp', 'rate', 'total', 'total_amount'}.contains(key)
            && raw is String ? (num.tryParse(raw) ?? raw) : raw;
      }
      return result;
    }
    return value;
  }
}

class ApiException implements Exception {
  const ApiException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}
