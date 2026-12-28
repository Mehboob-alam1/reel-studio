import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/project.dart';

class ExportJob {
  const ExportJob({
    required this.id,
    required this.status,
    required this.progress,
    this.url,
    this.error,
  });

  final String id;
  final String status;
  final double progress;
  final String? url;
  final String? error;

  bool get isDone => status == 'done';
  bool get isFailed => status == 'failed' || status == 'cancelled';
}

class ExportClient {
  ExportClient({
    required this.apiBase,
    this.authToken,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String apiBase;
  final String? authToken;
  final http.Client _client;

  Map<String, String> get _headers {
    final token = authToken;
    if (token == null || token.isEmpty) return const {};
    return {'Authorization': 'Bearer $token'};
  }

  Future<ExportJob> start(Project project) async {
    final payload = project.toExportPayload();
    final request = http.MultipartRequest('POST', Uri.parse('$apiBase/jobs'));
    request.headers.addAll(_headers);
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
    return _jobFrom(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<ExportJob> status(String id) async {
    final response = await _client.get(
      Uri.parse('$apiBase/jobs/$id'),
      headers: _headers,
    );
    if (response.statusCode != 200) {
      throw Exception(response.body);
    }
    return _jobFrom(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> cancel(String id) async {
    await _client.post(
      Uri.parse('$apiBase/jobs/$id/cancel'),
      headers: _headers,
    );
  }

  Future<ExportJob> waitFor(
    String id, {
    required void Function(ExportJob job) onProgress,
    Duration interval = const Duration(milliseconds: 400),
  }) async {
    while (true) {
      final job = await status(id);
      onProgress(job);
      if (job.isDone || job.isFailed) return job;
      await Future<void>.delayed(interval);
    }
  }

  Uri videoUrl(String path) {
    if (path.startsWith('http')) return Uri.parse(path);
    return Uri.parse('$apiBase$path');
  }

  ExportJob _jobFrom(Map<String, dynamic> json) => ExportJob(
        id: json['id'] as String,
        status: json['status'] as String,
        progress: (json['progress'] as num?)?.toDouble() ?? 0,
        url: json['url'] as String?,
        error: json['error'] as String?,
      );
}
