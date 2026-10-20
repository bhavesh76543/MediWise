import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:mediwise_pc/core/config/app_config.dart';

class LocalApi {
  static const baseUrl = AppConfig.backendUrl;

  static String newRequestId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<dynamic> request(String method, String path, [Map<String, dynamic>? body]) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final request = await client.openUrl(method, Uri.parse('$baseUrl$path'));
      request.headers.contentType = ContentType.json;
      if (body != null) request.write(jsonEncode(body));
      final response = await request.close();
      final text = await utf8.decoder.bind(response).join();
      if (response.statusCode >= 400) {
        String message = 'Request failed (${response.statusCode})';
        try {
          final detail = jsonDecode(text)['detail'];
          if (detail is String) message = detail;
        } catch (_) {}
        throw Exception(message);
      }
      return text.isEmpty ? null : jsonDecode(text);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> uploadExcel(
      String path, String filename, Map<String, dynamic> mapping) async {
    final file = File(path);
    final size = await file.length();
    if (size == 0 || size > 20 * 1024 * 1024) {
      throw Exception('Choose a non-empty Excel file up to 20 MB');
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final request = await client.postUrl(Uri.parse('$baseUrl/purchases/import-excel'));
      request.headers.contentType = ContentType.binary;
      request.headers.set('X-Filename', Uri.encodeComponent(filename));
      request.headers.set('X-Column-Mapping',
          base64Url.encode(utf8.encode(jsonEncode(mapping))));
      request.contentLength = size;
      await request.addStream(file.openRead());
      final response = await request.close();
      final text = await utf8.decoder.bind(response).join();
      if (response.statusCode >= 400) {
        final detail = jsonDecode(text)['detail'];
        throw Exception(detail.toString());
      }
      return jsonDecode(text) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }
}
