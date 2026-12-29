import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_repository.dart';
import '../templates/template_store.dart';
import 'project_store.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final auth = AuthRepository();
  final store = ProjectStore();
  final templates = TemplateStore();
  bool admin = false;
  String? error;

  @override
  void initState() {
    super.initState();
    templates.isAdmin().then((value) {
      if (mounted) setState(() => admin = value);
    });
  }

  Future<void> _create() async {
    try {
      await store.ensureUserDoc();
      final id = await store.create('Untitled reel');
      if (mounted) context.go('/editor/$id');
    } catch (err) {
      setState(() => error = '$err');
    }
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This removes your projects, uploaded files, and sign-in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await store.deleteAllMine();
      await auth.deleteAccount();
    } catch (err) {
      setState(() => error = '$err');
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = auth.currentUser?.email ?? 'Signed in';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your reels'),
        actions: [
          TextButton(
            onPressed: () => context.go('/billing'),
            child: const Text('Plans'),
          ),
          if (admin)
            TextButton(
              onPressed: () => context.go('/admin'),
              child: const Text('Admin'),
            ),
          TextButton(
            onPressed: () => auth.signOut(),
            child: const Text('Sign out'),
          ),
          TextButton(
            onPressed: _deleteAccount,
            child: const Text('Delete account'),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'templates',
            onPressed: () => context.go('/templates'),
            icon: const Icon(Icons.video_library_outlined),
            label: const Text('Templates'),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'create',
            onPressed: () => context.go('/create'),
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Create reel'),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'new',
            onPressed: _create,
            icon: const Icon(Icons.add),
            label: const Text('New reel'),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(email),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(error!, style: const TextStyle(color: Colors.redAccent)),
            ),
          Expanded(
            child: StreamBuilder<List<SavedProject>>(
              stream: store.watchMine(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('${snapshot.error}'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snapshot.data!;
                if (items.isEmpty) {
                  return const Center(
                    child: Text('No reels yet. Create one to start editing.'),
                  );
                }
                return ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return ListTile(
                      title: Text(item.name),
                      subtitle: Text(
                        item.updatedAt?.toLocal().toString() ?? 'Not saved yet',
                      ),
                      onTap: () => context.go('/editor/${item.id}'),
                      trailing: IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => store.deleteProject(item.id),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
