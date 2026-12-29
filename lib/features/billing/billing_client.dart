import 'dart:convert';

import 'package:http/http.dart' as http;

class BillingClient {
  BillingClient({required this.apiBase, this.authToken});

  final String apiBase;
  final String? authToken;

  Map<String, String> get _headers {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = authToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Future<Map<String, dynamic>> plans() => _get('/billing/plans');

  Future<Map<String, dynamic>> me() => _get('/billing/me');

  Future<Map<String, dynamic>> checkout() => _get('/billing/checkout');

  Future<Map<String, dynamic>> portal() async {
    final response = await http.post(
      Uri.parse('$apiBase/billing/portal'),
      headers: _headers,
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final response = await http.get(
      Uri.parse('$apiBase$path'),
      headers: _headers,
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
