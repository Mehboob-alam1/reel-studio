import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/project.dart';

class ExportClient {
  ExportClient({required this.apiBase, http.Client? client})
      : _client = client ?? http.Client();

  final String apiBase;
  final http.Client _client;

  Future<Uri> render(Project project) async {
    final payload = project.toExportPayload();
    final request = http.MultipartRequest('POST', Uri.parse('$apiBase/render'));
    request.fields['project'] = jsonEncode(payload.project);
    for (final file in payload.files) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'files',
          await file.readAsBytes(),
          filename: file.name,
        ),
      );
    }
    final response = await http.Response.fromStream(await _client.send(request));
    if (response.statusCode != 200) {
      throw Exception(response.body);
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return Uri.parse('$apiBase${body['url']}');
  }
}
