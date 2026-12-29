import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class CreateClient {
  CreateClient({
    required this.apiBase,
    this.authToken,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String apiBase;
  final String? authToken;
  final http.Client _client;

  Map<String, String> get _headers {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = authToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Future<Map<String, dynamic>> status() => _get('/ai/status');

  Future<Map<String, dynamic>> script({
    required String text,
    required String language,
    required String tone,
    required double targetSeconds,
  }) {
    return _post('/ai/script', {
      'text': text,
      'language': language,
      'tone': tone,
      'targetSeconds': targetSeconds,
    });
  }

  Future<Map<String, dynamic>> voices() => _get('/ai/voices');

  Future<Map<String, dynamic>> voice({
    required String text,
    required String voice,
    required String tone,
  }) {
    return _post('/ai/voice', {
      'text': text,
      'voice': voice,
      'tone': tone,
    });
  }

  Future<Map<String, dynamic>> captions({
    required String text,
    required double duration,
  }) {
    return _post('/ai/captions', {
      'text': text,
      'duration': duration,
    });
  }

  Future<List<Map<String, dynamic>>> stock(String query) async {
    final body = await _get('/ai/stock?q=${Uri.encodeQueryComponent(query)}');
    return [
      for (final item in (body['items'] as List? ?? const []))
        Map<String, dynamic>.from(item as Map),
    ];
  }

  Future<({Uint8List bytes, Map<String, dynamic> source, String contentType})>
      importStock(String title) async {
    final body = await _post('/ai/stock/import', {'title': title});
    return (
      bytes: base64Decode(body['dataBase64'] as String),
      source: Map<String, dynamic>.from(body['source'] as Map),
      contentType: body['contentType'] as String? ?? 'image/jpeg',
    );
  }

  Future<Map<String, dynamic>> imageQuote(int count) {
    return _get('/ai/images/quote?count=$count');
  }

  Future<({Uint8List bytes, String contentType, double? estimatedUsd})>
      generateImage({
    required String scene,
    required String character,
    required String artStyle,
  }) async {
    final body = await _post('/ai/images', {
      'scene': scene,
      'character': character,
      'artStyle': artStyle,
    });
    return (
      bytes: base64Decode(body['dataBase64'] as String),
      contentType: body['contentType'] as String? ?? 'image/png',
      estimatedUsd: (body['estimatedUsd'] as num?)?.toDouble(),
    );
  }

  Future<Uint8List> audioBytes(String audioUrl) async {
    final response = await _client.get(Uri.parse('$apiBase$audioUrl'));
    if (response.statusCode != 200) {
      throw Exception(response.body);
    }
    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final response = await _client.get(
      Uri.parse('$apiBase$path'),
      headers: _headers,
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await _client.post(
      Uri.parse('$apiBase$path'),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    if (response.statusCode != 200) {
      var message = response.body;
      try {
        final parsed = jsonDecode(response.body);
        if (parsed is Map && parsed['detail'] != null) {
          message = '${parsed['detail']}';
        }
      } catch (_) {}
      throw Exception(message);
    }
    return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
  }
}
