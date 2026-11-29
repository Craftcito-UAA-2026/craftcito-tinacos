import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class ApiFailure implements Exception {
  final String message;
  final int? statusCode;
  ApiFailure(this.message, {this.statusCode});
  @override
  String toString() => message;
}

class ApiClient {
  static const baseUrl = String.fromEnvironment('API_BASE_URL',
    defaultValue: 'http://localhost:8000');
  final http.Client client;
  void Function(String token)? onUnauthorized;
  ApiClient({http.Client? client}) : client = client ?? http.Client();

  Future<dynamic> request(String path, {String method = 'GET',
      String? token, Map<String, dynamic>? body}) async {
    final headers = <String, String>{
      if (method == 'POST') 'Content-Type': 'application/json',
    };
    if (token != null && token.isNotEmpty) headers['Authorization'] = 'Bearer $token';
    try {
      final uri = Uri.parse('$baseUrl$path');
      final response = await (method == 'POST'
        ? client.post(uri, headers: headers, body: jsonEncode(body)).timeout(const Duration(seconds: 8))
        : client.get(uri, headers: headers).timeout(const Duration(seconds: 8)));
      dynamic data;
      try {
        data = jsonDecode(utf8.decode(response.bodyBytes, allowMalformed: true));
      } on FormatException {
        data = null;
      }
      if (response.statusCode >= 400) {
        if (response.statusCode == 401 && token != null && token.isNotEmpty) {
          onUnauthorized?.call(token);
        }
        throw ApiFailure(data is Map && data['detail'] != null
            ? data['detail'].toString() : 'Error HTTP ${response.statusCode}',
            statusCode: response.statusCode);
      }
      return data;
    } on ApiFailure {
      rethrow;
    } catch (_) {
      throw ApiFailure('No se pudo conectar con el servidor $baseUrl');
    }
  }

  Future<void> uploadEvidence({required String zone, required int orderId,
    required String token, required List<int> bytes, required String filename}) async {
    final uri = Uri.parse('$baseUrl/v1/orders/$zone/$orderId/evidence');
    final req = http.MultipartRequest('POST', uri)
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename,
        contentType: filename.toLowerCase().endsWith('.png')
          ? MediaType('image', 'png') : MediaType('image', 'jpeg')));
    final response = await client.send(req).timeout(const Duration(seconds: 15));
    if (response.statusCode >= 400) {
      if (response.statusCode == 401) onUnauthorized?.call(token);
      final text = await response.stream.bytesToString();
      throw ApiFailure('No se guardó evidencia (${response.statusCode}): $text');
    }
  }
}
