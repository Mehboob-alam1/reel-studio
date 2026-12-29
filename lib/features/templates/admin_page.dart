import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../editor/domain/caption_style.dart';
import 'template_store.dart';

class AdminTemplatesPage extends StatefulWidget {
  const AdminTemplatesPage({super.key});

  @override
  State<AdminTemplatesPage> createState() => _AdminTemplatesPageState();
}

class _AdminTemplatesPageState extends State<AdminTemplatesPage> {
  final store = TemplateStore();
  bool? admin;
  String? error;

  @override
  void initState() {
    super.initState();
    store.isAdmin().then((value) {
      if (mounted) setState(() => admin = value);
    });
  }

  Future<void> _edit([ReelTemplate? existing]) async {
    final saved = await showDialog<ReelTemplate>(
      context: context,
      builder: (context) => _TemplateEditor(existing: existing),
    );
    if (saved == null) return;
    try {
      await store.save(saved);
    } catch (err) {
      setState(() => error = '$err');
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
          title: const Text('Template admin'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/templates'),
          ),
        ),
        body: const Center(child: Text('This page is only for admins.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Template admin'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/templates'),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add template'),
      ),
      body: Column(
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(error!, style: const TextStyle(color: Colors.redAccent)),
            ),
          Expanded(
            child: StreamBuilder<List<ReelTemplate>>(
              stream: store.watchAll(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('${snapshot.error}'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snapshot.data!;
                return ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return SwitchListTile(
                      title: Text(item.name),
                      subtitle: Text(
                        '${item.niche} · ${item.enabled ? 'Enabled' : 'Disabled'}',
                      ),
                      value: item.enabled,
                      onChanged: (value) => store.setEnabled(item.id, value),
                      secondary: IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit),
                        onPressed: () => _edit(item),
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

class _TemplateEditor extends StatefulWidget {
  const _TemplateEditor({this.existing});

  final ReelTemplate? existing;

  @override
  State<_TemplateEditor> createState() => _TemplateEditorState();
}

class _TemplateEditorState extends State<_TemplateEditor> {
  late final id = TextEditingController(text: widget.existing?.id ?? '');
  late final name = TextEditingController(text: widget.existing?.name ?? '');
  late final niche = TextEditingController(text: widget.existing?.niche ?? '');
  late final style = TextEditingController(text: widget.existing?.style ?? '');
  late final scriptPrompt =
      TextEditingController(text: widget.existing?.scriptPrompt ?? '');
  late final scriptStructure =
      TextEditingController(text: widget.existing?.scriptStructure ?? '');
  late final artStylePrompt =
      TextEditingController(text: widget.existing?.artStylePrompt ?? '');
  late final voice = TextEditingController(text: widget.existing?.voice ?? 'Samantha');
  late final musicMood =
      TextEditingController(text: widget.existing?.musicMood ?? '');
  late String captionStyle = widget.existing?.captionStyle ?? 'highlight';
  late String motion = widget.existing?.motion ?? 'zoom';
  late String transition = widget.existing?.transition ?? 'fade';
  late String aspectRatio = widget.existing?.aspectRatio ?? '9:16';
  late double pacing = widget.existing?.pacingSeconds ?? 4;

  @override
  void dispose() {
    id.dispose();
    name.dispose();
    niche.dispose();
    style.dispose();
    scriptPrompt.dispose();
    scriptStructure.dispose();
    artStylePrompt.dispose();
    voice.dispose();
    musicMood.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add template' : 'Edit template'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: id,
                enabled: widget.existing == null,
                decoration: const InputDecoration(labelText: 'Id'),
              ),
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                controller: niche,
                decoration: const InputDecoration(labelText: 'Niche'),
              ),
              TextField(
                controller: style,
                decoration: const InputDecoration(labelText: 'Style'),
              ),
              TextField(
                controller: scriptPrompt,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Script prompt'),
              ),
              TextField(
                controller: scriptStructure,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Script structure'),
              ),
              TextField(
                controller: artStylePrompt,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Art style prompt'),
              ),
              TextField(
                controller: voice,
                decoration: const InputDecoration(labelText: 'Voice'),
              ),
              TextField(
                controller: musicMood,
                decoration: const InputDecoration(labelText: 'Music mood'),
              ),
              DropdownButtonFormField<String>(
                initialValue: captionPresets.containsKey(captionStyle)
                    ? captionStyle
                    : 'highlight',
                decoration: const InputDecoration(labelText: 'Caption style'),
                items: [
                  for (final entry in captionPresets.entries)
                    DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                ],
                onChanged: (value) =>
                    setState(() => captionStyle = value ?? captionStyle),
              ),
              DropdownButtonFormField<String>(
                initialValue: motion,
                decoration: const InputDecoration(labelText: 'Motion'),
                items: const [
                  DropdownMenuItem(value: 'none', child: Text('None')),
                  DropdownMenuItem(value: 'zoom', child: Text('Slow zoom')),
                  DropdownMenuItem(value: 'pan', child: Text('Pan')),
                ],
                onChanged: (value) => setState(() => motion = value ?? motion),
              ),
              DropdownButtonFormField<String>(
                initialValue: transition,
                decoration: const InputDecoration(labelText: 'Transition'),
                items: const [
                  DropdownMenuItem(value: 'cut', child: Text('Cut')),
                  DropdownMenuItem(value: 'fade', child: Text('Fade')),
                  DropdownMenuItem(value: 'crossfade', child: Text('Crossfade')),
                  DropdownMenuItem(value: 'slide', child: Text('Slide')),
                ],
                onChanged: (value) =>
                    setState(() => transition = value ?? transition),
              ),
              DropdownButtonFormField<String>(
                initialValue: aspectRatio,
                decoration: const InputDecoration(labelText: 'Aspect ratio'),
                items: const [
                  DropdownMenuItem(value: '9:16', child: Text('9:16')),
                  DropdownMenuItem(value: '1:1', child: Text('1:1')),
                  DropdownMenuItem(value: '16:9', child: Text('16:9')),
                ],
                onChanged: (value) =>
                    setState(() => aspectRatio = value ?? aspectRatio),
              ),
              Text('Pacing ${pacing.toStringAsFixed(1)}s'),
              Slider(
                value: pacing.clamp(2, 8),
                min: 2,
                max: 8,
                onChanged: (value) => setState(() => pacing = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final templateId = id.text.trim();
            if (templateId.isEmpty || name.text.trim().isEmpty) return;
            Navigator.pop(
              context,
              ReelTemplate(
                id: templateId,
                name: name.text.trim(),
                niche: niche.text.trim(),
                style: style.text.trim(),
                scriptPrompt: scriptPrompt.text.trim(),
                scriptStructure: scriptStructure.text.trim(),
                artStylePrompt: artStylePrompt.text.trim(),
                voice: voice.text.trim(),
                captionStyle: captionStyle,
                musicMood: musicMood.text.trim(),
                pacingSeconds: pacing,
                transition: transition,
                motion: motion,
                aspectRatio: aspectRatio,
                enabled: widget.existing?.enabled ?? true,
                sampleReady: widget.existing?.sampleReady ?? false,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
