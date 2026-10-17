import 'dart:convert';
import 'dart:io';

class Medicine {
  const Medicine(this.data);
  final Map<String, dynamic> data;

  String get id => data['id'] as String;
  String get name => data['medicine_name'] as String;
  String get batch => (data['batch_no'] as String?) ?? '';
  String get expiry => (data['expiry_date'] as String?) ?? '';
  String get mrp => data['mrp'].toString();
  String get rate => data['rate'].toString();
  int get quantity => data['quantity'] as int;
}

class LocalApi {
  static const baseUrl = 'http://127.0.0.1:8001';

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

  Future<List<Medicine>> medicines() async {
    final rows = await request('GET', '/medicines') as List<dynamic>;
    return rows.map((row) => Medicine(row as Map<String, dynamic>)).toList();
  }

  Future<List<Map<String, dynamic>>> rows(String path) async {
    final result = await request('GET', path) as List<dynamic>;
    return result.cast<Map<String, dynamic>>();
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
