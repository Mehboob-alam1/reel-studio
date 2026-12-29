import 'dart:convert';

import 'package:http/http.dart' as http;

class OpsClient {
  OpsClient({required this.apiBase, this.authToken});

  final String apiBase;
  final String? authToken;

  Future<Map<String, dynamic>> users() => _get('/admin/users');
  Future<Map<String, dynamic>> usage() => _get('/admin/usage');
  Future<Map<String, dynamic>> failedJobs() => _get('/admin/jobs');

  Future<Map<String, dynamic>> _get(String path) async {
    final headers = <String, String>{};
    final token = authToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    final response = await http.get(Uri.parse('$apiBase$path'), headers: headers);
    final body = jsonDecode(response.body);
    if (response.statusCode != 200) {
      final detail = body is Map ? body['detail'] : response.body;
      throw Exception(detail ?? 'Request failed');
    }
    return Map<String, dynamic>.from(body as Map);
  }
}
