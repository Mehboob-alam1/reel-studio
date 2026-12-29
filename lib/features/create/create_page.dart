import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../core/config.dart';
import '../editor/domain/audio_clip.dart';
import '../editor/domain/caption_style.dart';
import '../editor/domain/media_clip.dart';
import '../editor/domain/project.dart';
import '../editor/domain/text_clip.dart';
import '../projects/project_store.dart';
import '../templates/template_store.dart';
import 'create_client.dart';

class _SceneDraft {
  _SceneDraft({required this.text, required this.duration});

  String text;
  double duration;
  Uint8List? audioBytes;
  String? audioName;
  List<TextWord> words = [];
  String timingNote = '';
  XFile? image;
  Uint8List? imageBytes;
  AssetSource? source;
  String stockQuery = '';
  List<Map<String, dynamic>> stockHits = [];
}

class CreatePage extends StatefulWidget {
  const CreatePage({super.key, this.templateId});

  final String? templateId;

  @override
  State<CreatePage> createState() => _CreatePageState();
}

class _CreatePageState extends State<CreatePage> {
  final topic = TextEditingController();
  final character = TextEditingController(text: 'the same person');
  final store = ProjectStore();
  final templates = TemplateStore();
  final scenes = <_SceneDraft>[];
  int step = 0;
  String language = 'English';
  String tone = 'clear';
  double targetSeconds = 30;
  String voiceId = '';
  List<Map<String, dynamic>> voiceChoices = [];
  String scriptNote = '';
  String voiceDisclosure = '';
  bool busy = false;
  String? error;
  VideoPlayerController? preview;
  int? playingScene;
  ReelTemplate? template;
  String captionPreset = 'highlight';
  String motion = 'none';
  String transition = 'cut';
  String ratio = '9:16';
  Map<String, dynamic>? imageQuote;

  @override
  void initState() {
    super.initState();
    final id = widget.templateId;
    if (id != null && id.isNotEmpty) {
      _loadTemplate(id);
    }
  }

  Future<void> _loadTemplate(String id) async {
    try {
      ReelTemplate? loaded;
      try {
        loaded = await templates.getById(id);
      } catch (_) {
        loaded = null;
      }
      if (loaded == null) {
        final token = await FirebaseAuth.instance.currentUser?.getIdToken();
        final items = await templates.loadEnabled(
          apiBase: apiBase,
          authToken: token,
        );
        for (final item in items) {
          if (item.id == id) loaded = item;
        }
      }
      final chosen = loaded;
      if (!mounted || chosen == null) return;
      setState(() {
        template = chosen;
        topic.text =
            '${chosen.scriptPrompt}\n\nStructure: ${chosen.scriptStructure}';
        captionPreset = chosen.captionStyle;
        motion = chosen.motion;
        transition = chosen.transition;
        ratio = chosen.aspectRatio;
        targetSeconds = chosen.niche == 'Sleep stories' ? 60 : 30;
      });
    } catch (err) {
      if (mounted) setState(() => error = '$err');
    }
  }

  @override
  void dispose() {
    topic.dispose();
    character.dispose();
    preview?.dispose();
    super.dispose();
  }

  Future<CreateClient> _client() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    return CreateClient(apiBase: apiBase, authToken: token);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (err) {
      if (mounted) setState(() => error = '$err');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _makeScenes() async {
    await _run(() async {
      final client = await _client();
      final status = await client.status();
      final result = await client.script(
        text: topic.text,
        language: language,
        tone: tone,
        targetSeconds: targetSeconds,
      );
      final voices = await client.voices();
      final voiceList = voices['voices'] as List? ?? const [];
      scenes
        ..clear()
        ..addAll([
          for (final item in (result['scenes'] as List? ?? const []))
            _SceneDraft(
              text: (item as Map)['text'] as String? ?? '',
              duration: ((item)['duration'] as num?)?.toDouble() ?? 3,
            ),
        ]);
      scriptNote = result['note'] as String? ??
          (status['scriptWritesNewText'] == true
              ? 'Script drafted by the server model. Edit any scene.'
              : 'Edit the scenes before continuing.');
      voiceDisclosure = voices['disclosure'] as String? ?? '';
      voiceChoices = [
        for (final item in voiceList) Map<String, dynamic>.from(item as Map),
      ];
      if (voiceChoices.isNotEmpty) {
        voiceId = voiceChoices.first['id'] as String? ?? '';
      }
      final wanted = template?.voice;
      if (wanted != null &&
          voiceChoices.any((voice) => voice['id'] == wanted)) {
        voiceId = wanted;
      }
      final pacing = template?.pacingSeconds;
      if (pacing != null) {
        for (final scene in scenes) {
          scene.duration = pacing;
        }
      }
      step = 1;
    });
  }

  Future<void> _speakScene(int index) async {
    await _run(() async {
      final scene = scenes[index];
      final client = await _client();
      final result = await client.voice(
        text: scene.text,
        voice: voiceId,
        tone: tone,
      );
      final audioUrl = result['audioUrl'] as String;
      final bytes = await client.audioBytes(audioUrl);
      scene.audioBytes = bytes;
      scene.audioName = 'voice-$index.m4a';
      scene.duration = (result['duration'] as num).toDouble();
      scene.timingNote = result['timingNote'] as String? ?? '';
      scene.words = [
        for (final word in (result['words'] as List? ?? const []))
          TextWord.fromJson(Map<String, dynamic>.from(word as Map)),
      ];
      await _play(index, '$apiBase$audioUrl');
    });
  }

  Future<void> _play(int index, String url) async {
    await preview?.dispose();
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
      await controller.play();
      preview = controller;
      playingScene = index;
      setState(() {});
    } catch (_) {
      await controller.dispose();
      preview = null;
      playingScene = null;
      setState(() {});
    }
  }

  Future<void> _pickImage(int index) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    setState(() {
      scenes[index].image = picked;
      scenes[index].imageBytes = bytes;
      scenes[index].source = const AssetSource(
        provider: 'upload',
        author: 'You',
        license: 'User upload',
      );
    });
  }

  Future<void> _searchStock(int index) async {
    await _run(() async {
      final client = await _client();
      scenes[index].stockHits = await client.stock(scenes[index].stockQuery);
    });
  }

  Future<void> _loadQuote() async {
    await _run(() async {
      final client = await _client();
      imageQuote = await client.imageQuote(scenes.isEmpty ? 1 : scenes.length);
    });
  }

  Future<bool> _confirmImageCost(int count) async {
    final client = await _client();
    final quote = await client.imageQuote(count);
    imageQuote = quote;
    if (!mounted) return false;
    final ready = quote['ready'] == true;
    final usd = quote['estimatedUsd'];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Generate images?'),
        content: Text(
          ready
              ? 'This will request $count image${count == 1 ? '' : 's'}. '
                  'Estimated image output cost: \$${usd ?? 'unknown'}. '
                  '${quote['note']}'
              : '${quote['note']}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: ready ? () => Navigator.pop(context, true) : null,
            child: const Text('Generate'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _generateScene(int index) async {
    final ok = await _confirmImageCost(1);
    if (!ok) return;
    await _run(() async {
      final client = await _client();
      final generated = await client.generateImage(
        scene: scenes[index].text,
        character: character.text.trim().isEmpty
            ? 'the same person'
            : character.text.trim(),
        artStyle: template?.artStylePrompt ?? 'Simple illustration, no text.',
      );
      final file = XFile.fromData(
        generated.bytes,
        name: 'scene-$index.png',
        mimeType: generated.contentType,
      );
      scenes[index].image = file;
      scenes[index].imageBytes = generated.bytes;
      scenes[index].source = AssetSource(
        provider: 'openai',
        author: 'Reel Studio image model',
        license: 'Generated for this project',
        title: scenes[index].text,
      );
    });
  }

  Future<void> _generateAll() async {
    final ok = await _confirmImageCost(scenes.length);
    if (!ok) return;
    await _run(() async {
      final client = await _client();
      for (var i = 0; i < scenes.length; i++) {
        final generated = await client.generateImage(
          scene: scenes[i].text,
          character: character.text.trim().isEmpty
              ? 'the same person'
              : character.text.trim(),
          artStyle: template?.artStylePrompt ?? 'Simple illustration, no text.',
        );
        scenes[i].image = XFile.fromData(
          generated.bytes,
          name: 'scene-$i.png',
          mimeType: generated.contentType,
        );
        scenes[i].imageBytes = generated.bytes;
        scenes[i].source = AssetSource(
          provider: 'openai',
          author: 'Reel Studio image model',
          license: 'Generated for this project',
          title: scenes[i].text,
        );
      }
    });
  }

  Future<void> _useStock(int index, Map<String, dynamic> hit) async {
    await _run(() async {
      final client = await _client();
      final imported = await client.importStock(hit['title'] as String);
      final name = (hit['title'] as String).replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final file = XFile.fromData(
        imported.bytes,
        name: name.endsWith('.jpg') || name.endsWith('.png') ? name : '$name.jpg',
        mimeType: imported.contentType,
      );
      scenes[index].image = file;
      scenes[index].imageBytes = imported.bytes;
      scenes[index].source = AssetSource.fromJson(imported.source);
    });
  }

  Future<void> _refreshCaptions() async {
    await _run(() async {
      final client = await _client();
      for (final scene in scenes) {
        if (scene.words.isNotEmpty && scene.audioBytes != null) continue;
        final result = await client.captions(
          text: scene.text,
          duration: scene.duration,
        );
        scene.timingNote = result['timingNote'] as String? ?? scene.timingNote;
        scene.words = [
          for (final word in (result['words'] as List? ?? const []))
            TextWord.fromJson(Map<String, dynamic>.from(word as Map)),
        ];
      }
    });
  }

  Future<void> _openEditor() async {
    if (scenes.any((scene) => scene.image == null)) {
      setState(() => error = 'Add an image for every scene.');
      return;
    }
    await _run(() async {
      var timeline = 0.0;
      final video = <MediaClip>[];
      final voice = <AudioClip>[];
      final text = <TextClip>[];
      for (var i = 0; i < scenes.length; i++) {
        final scene = scenes[i];
        final duration = scene.duration < 0.2 ? 0.2 : scene.duration;
        video.add(
          MediaClip(
            file: scene.image!,
            kind: MediaKind.image,
            sourceLength: duration,
            duration: duration,
            timelineStart: timeline,
            source: scene.source,
            motion: motion,
            transition: TransitionType.values.firstWhere(
              (value) => value.name == transition,
              orElse: () => TransitionType.cut,
            ),
          ),
        );
        if (scene.audioBytes != null) {
          voice.add(
            AudioClip(
              file: XFile.fromData(
                scene.audioBytes!,
                name: scene.audioName ?? 'voice-$i.m4a',
                mimeType: 'audio/mp4',
              ),
              role: AudioRole.voice,
              sourceLength: duration,
              duration: duration,
              timelineStart: timeline,
            ),
          );
        }
        text.add(
          TextClip(
            text: scene.text,
            timelineStart: timeline,
            duration: duration,
            style: CaptionStyle(preset: captionPreset),
            words: [
              for (final word in scene.words)
                TextWord(
                  text: word.text,
                  start: word.start + timeline,
                  end: word.end + timeline,
                ),
            ],
          ),
        );
        timeline += duration;
      }
      final project = Project(
        ratio: ratio,
        video: video,
        voice: voice,
        text: text,
      );
      await store.ensureUserDoc();
      final id = await store.create(topic.text.trim().isEmpty ? 'Created reel' : topic.text.trim());
      await store.save(id, topic.text.trim().isEmpty ? 'Created reel' : topic.text.trim(), project);
      if (mounted) context.go('/editor/$id');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create reel'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Step ${step + 1} of 5', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(error!, style: const TextStyle(color: Colors.redAccent)),
            ),
          if (busy) const LinearProgressIndicator(),
          const SizedBox(height: 12),
          if (step == 0) _topicStep(),
          if (step == 1) _scriptStep(),
          if (step == 2) _voiceStep(),
          if (step == 3) _visualStep(),
          if (step == 4) _captionStep(),
        ],
      ),
    );
  }

  Widget _topicStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (template != null) ...[
          Text('Template: ${template!.name}'),
          Text('${template!.niche} · ${template!.style}'),
          Text(
            'Music mood: ${template!.musicMood}. No music file is included; add a track you have rights to in the editor.',
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: topic,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Topic or your own script',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: language,
          decoration: const InputDecoration(labelText: 'Language'),
          items: const [
            DropdownMenuItem(value: 'English', child: Text('English')),
            DropdownMenuItem(value: 'Urdu', child: Text('Urdu')),
            DropdownMenuItem(value: 'Spanish', child: Text('Spanish')),
            DropdownMenuItem(value: 'Hindi', child: Text('Hindi')),
          ],
          onChanged: (value) => setState(() => language = value ?? language),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: tone,
          decoration: const InputDecoration(labelText: 'Tone'),
          items: const [
            DropdownMenuItem(value: 'clear', child: Text('Clear')),
            DropdownMenuItem(value: 'calm', child: Text('Calm')),
            DropdownMenuItem(value: 'curious', child: Text('Curious')),
            DropdownMenuItem(value: 'serious', child: Text('Serious')),
          ],
          onChanged: (value) => setState(() => tone = value ?? tone),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<double>(
          initialValue: targetSeconds,
          decoration: const InputDecoration(labelText: 'Length'),
          items: const [
            DropdownMenuItem(value: 15, child: Text('About 15 seconds')),
            DropdownMenuItem(value: 30, child: Text('About 30 seconds')),
            DropdownMenuItem(value: 45, child: Text('About 45 seconds')),
            DropdownMenuItem(value: 60, child: Text('About 60 seconds')),
          ],
          onChanged: (value) => setState(() => targetSeconds = value ?? targetSeconds),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : _makeScenes,
          child: const Text('Make scenes'),
        ),
      ],
    );
  }

  Widget _scriptStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(scriptNote),
        const SizedBox(height: 8),
        const Text(
          'Review and edit the script before generating images. Image cost is shown on the visuals step, before any image is requested.',
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < scenes.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextFormField(
              initialValue: scenes[i].text,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: 'Scene ${i + 1}',
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) => scenes[i].text = value,
            ),
          ),
        TextButton(
          onPressed: () => setState(() {
            scenes.add(_SceneDraft(text: '', duration: 3));
          }),
          child: const Text('Add scene'),
        ),
        FilledButton(
          onPressed: busy
              ? null
              : () {
                  if (scenes.every((scene) => scene.text.trim().isEmpty)) {
                    setState(() => error = 'Write at least one scene.');
                    return;
                  }
                  setState(() => step = 2);
                },
          child: const Text('Continue to voice'),
        ),
      ],
    );
  }

  Widget _voiceStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(voiceDisclosure),
        const SizedBox(height: 8),
        if (voiceChoices.isNotEmpty)
          DropdownButtonFormField<String>(
            initialValue: voiceId.isEmpty ? null : voiceId,
            decoration: const InputDecoration(labelText: 'Voice'),
            items: [
              for (final voice in voiceChoices)
                DropdownMenuItem(
                  value: voice['id'] as String,
                  child: Text(voice['label'] as String? ?? voice['id'] as String),
                ),
            ],
            onChanged: (value) => setState(() => voiceId = value ?? voiceId),
          ),
        const SizedBox(height: 8),
        const Text(
          'Each scene is spoken, then you can play it back. Word timing is estimated from the script unless the server is set to recognise the audio.',
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < scenes.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Scene ${i + 1}'),
            subtitle: Text(
              scenes[i].audioBytes == null
                  ? scenes[i].text
                  : '${scenes[i].duration.toStringAsFixed(1)}s · ${scenes[i].timingNote}',
            ),
            trailing: TextButton(
              onPressed: busy ? null : () => _speakScene(i),
              child: Text(scenes[i].audioBytes == null ? 'Speak' : 'Speak again'),
            ),
          ),
        if (playingScene != null)
          Text('Playing scene ${playingScene! + 1}'),
        FilledButton(
          onPressed: busy
              ? null
              : () {
                  if (scenes.any((scene) => scene.audioBytes == null)) {
                    setState(() => error = 'Speak every scene before continuing.');
                    return;
                  }
                  setState(() => step = 3);
                },
          child: const Text('Continue to visuals'),
        ),
      ],
    );
  }

  Widget _visualStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Use your own image, a licensed Wikimedia Commons file, or generate one image per scene. The author and licence are stored with the clip. No music is included; add a track you have rights to in the editor.',
        ),
        const SizedBox(height: 12),
        TextField(
          controller: character,
          decoration: const InputDecoration(
            labelText: 'Character to keep consistent',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: busy ? null : _loadQuote,
          child: const Text('Show image cost'),
        ),
        if (imageQuote != null) Text(imageQuote!['note'] as String? ?? ''),
        if (imageQuote != null && imageQuote!['estimatedUsd'] != null)
          Text('Estimated output cost: \$${imageQuote!['estimatedUsd']}'),
        FilledButton(
          onPressed: busy ? null : _generateAll,
          child: const Text('Generate images for every scene'),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < scenes.length; i++) _visualScene(i),
        FilledButton(
          onPressed: busy
              ? null
              : () {
                  if (scenes.any((scene) => scene.image == null)) {
                    setState(() => error = 'Add an image for every scene.');
                    return;
                  }
                  setState(() => step = 4);
                  _refreshCaptions();
                },
          child: const Text('Continue to captions'),
        ),
      ],
    );
  }

  Widget _visualScene(int index) {
    final scene = scenes[index];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Scene ${index + 1}', style: Theme.of(context).textTheme.titleMedium),
            if (scene.imageBytes != null) ...[
              const SizedBox(height: 8),
              Image.memory(scene.imageBytes!, height: 120, fit: BoxFit.cover),
              if (scene.source != null) Text(scene.source!.credit),
            ],
            TextButton(
              onPressed: busy ? null : () => _pickImage(index),
              child: const Text('Upload image'),
            ),
            TextButton(
              onPressed: busy ? null : () => _generateScene(index),
              child: Text(
                scene.imageBytes == null ? 'Generate image' : 'Regenerate image',
              ),
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Search free images'),
              onChanged: (value) => scene.stockQuery = value,
            ),
            TextButton(
              onPressed: busy ? null : () => _searchStock(index),
              child: const Text('Search'),
            ),
            for (final hit in scene.stockHits)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(hit['title'] as String? ?? ''),
                subtitle: Text('${hit['author']} · ${hit['license']}'),
                onTap: busy ? null : () => _useStock(index, hit),
              ),
          ],
        ),
      ),
    );
  }

  Widget _captionStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Edit the words and their times. Times are seconds from the start of the scene.'),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: captionPresets.containsKey(captionPreset)
              ? captionPreset
              : 'highlight',
          decoration: const InputDecoration(labelText: 'Caption style'),
          items: [
            for (final entry in captionPresets.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: (value) =>
              setState(() => captionPreset = value ?? captionPreset),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < scenes.length; i++) ...[
          Text('Scene ${i + 1}', style: Theme.of(context).textTheme.titleMedium),
          if (scenes[i].timingNote.isNotEmpty) Text(scenes[i].timingNote),
          for (var w = 0; w < scenes[i].words.length; w++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      initialValue: scenes[i].words[w].text,
                      decoration: const InputDecoration(labelText: 'Word'),
                      onChanged: (value) {
                        final word = scenes[i].words[w];
                        scenes[i].words[w] = TextWord(
                          text: value,
                          start: word.start,
                          end: word.end,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      initialValue: scenes[i].words[w].start.toStringAsFixed(2),
                      decoration: const InputDecoration(labelText: 'Start'),
                      onChanged: (value) {
                        final word = scenes[i].words[w];
                        scenes[i].words[w] = TextWord(
                          text: word.text,
                          start: double.tryParse(value) ?? word.start,
                          end: word.end,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      initialValue: scenes[i].words[w].end.toStringAsFixed(2),
                      decoration: const InputDecoration(labelText: 'End'),
                      onChanged: (value) {
                        final word = scenes[i].words[w];
                        scenes[i].words[w] = TextWord(
                          text: word.text,
                          start: word.start,
                          end: double.tryParse(value) ?? word.end,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
        ],
        FilledButton(
          onPressed: busy ? null : _openEditor,
          child: const Text('Open in editor'),
        ),
      ],
    );
  }
}
