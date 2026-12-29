import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../templates/template_store.dart';
import 'ops_client.dart';

class OpsAdminPage extends StatefulWidget {
  const OpsAdminPage({super.key});

  @override
  State<OpsAdminPage> createState() => _OpsAdminPageState();
}

class _OpsAdminPageState extends State<OpsAdminPage> {
  final store = TemplateStore();
  bool? admin;
  String? error;
  Map<String, dynamic>? users;
  Map<String, dynamic>? usage;
  Map<String, dynamic>? jobs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final isAdmin = await store.isAdmin();
    if (!mounted) return;
    setState(() => admin = isAdmin);
    if (!isAdmin) return;
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      final client = OpsClient(apiBase: apiBase, authToken: token);
      final nextUsers = await client.users();
      final nextUsage = await client.usage();
      final nextJobs = await client.failedJobs();
      if (!mounted) return;
      setState(() {
        users = nextUsers;
        usage = nextUsage;
        jobs = nextJobs;
        error = null;
      });
    } catch (err) {
      if (mounted) setState(() => error = '$err');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (admin == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (admin == false) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Admin'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/'),
          ),
        ),
        body: const Center(child: Text('This page is only for admins.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.redAccent)),
          _section('Users', users, (item) {
            final email = item['email'] ?? 'No email stored';
            final flag = item['admin'] == true ? 'admin' : 'user';
            return '$email · $flag · ${item['uid']}';
          }),
          _section('Usage', usage, (item) {
            return '${item['action'] ?? item['kind'] ?? 'event'} · ${item['ownerId'] ?? item['uid'] ?? ''}';
          }),
          _section('Failed jobs', jobs, (item) {
            return '${item['id']} · ${item['error'] ?? 'No error text'}';
          }),
        ],
      ),
    );
  }

  Widget _section(
    String title,
    Map<String, dynamic>? payload,
    String Function(Map<String, dynamic> item) line,
  ) {
    final items = (payload?['items'] as List?) ?? const [];
    final note = payload?['note'] as String?;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(note),
          ],
          const SizedBox(height: 8),
          if (payload == null)
            const Text('Loading…')
          else if (items.isEmpty)
            const Text('None yet.')
          else
            ...items.map((raw) {
              final item = Map<String, dynamic>.from(raw as Map);
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(line(item)),
              );
            }),
        ],
      ),
    );
  }
}
