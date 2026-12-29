import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../core/config.dart';
import 'template_store.dart';

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  final store = TemplateStore();
  String niche = 'All';
  String? playingId;
  VideoPlayerController? preview;
  bool admin = false;
  late Future<List<ReelTemplate>> loaded = _load();

  Future<List<ReelTemplate>> _load() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    return store.loadEnabled(apiBase: apiBase, authToken: token);
  }

  @override
  void initState() {
    super.initState();
    store.isAdmin().then((value) {
      if (mounted) setState(() => admin = value);
    });
  }

  @override
  void dispose() {
    preview?.dispose();
    super.dispose();
  }

  Future<void> _play(ReelTemplate template) async {
    await preview?.dispose();
    preview = null;
    playingId = null;
    if (!template.sampleReady) {
      setState(() {});
      return;
    }
    final controller = VideoPlayerController.networkUrl(
      Uri.parse('$apiBase/templates/${template.id}/sample'),
    );
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.play();
      preview = controller;
      playingId = template.id;
    } catch (_) {
      await controller.dispose();
      preview = null;
      playingId = null;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Templates'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
        actions: [
          if (admin)
            TextButton(
              onPressed: () => context.go('/templates/admin'),
              child: const Text('Admin'),
            ),
        ],
      ),
      body: FutureBuilder<List<ReelTemplate>>(
        future: loaded,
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
              child: Text(
                'No templates yet. Seed the starter set into Firestore, then reload.',
              ),
            );
          }
          final niches = <String>{
            'All',
            for (final item in items) item.niche,
          }.toList();
          final visible = niche == 'All'
              ? items
              : items.where((item) => item.niche == niche).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    for (final item in niches)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(item),
                          selected: niche == item,
                          onSelected: (_) => setState(() => niche = item),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final template = visible[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              template.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text('${template.niche} · ${template.style}'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                TextButton(
                                  onPressed: () => _play(template),
                                  child: const Text('Preview'),
                                ),
                                FilledButton(
                                  onPressed: () => context.go(
                                    '/create?template=${Uri.encodeQueryComponent(template.id)}',
                                  ),
                                  child: const Text('Use template'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (playingId == template.id &&
                                preview != null &&
                                preview!.value.isInitialized)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxHeight: 240,
                                    maxWidth: 180,
                                  ),
                                  child: AspectRatio(
                                    aspectRatio: preview!.value.aspectRatio,
                                    child: VideoPlayer(preview!),
                                  ),
                                ),
                              )
                            else
                              Text(
                                template.sampleReady
                                    ? 'Sample ready'
                                    : 'Sample video is not rendered yet',
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => setState(() => loaded = _load()),
        label: const Text('Reload'),
      ),
    );
  }
}
