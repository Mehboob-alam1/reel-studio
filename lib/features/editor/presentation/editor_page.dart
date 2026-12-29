import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../app.dart';
import '../../../core/config.dart';
import '../../projects/project_store.dart';
import '../data/export_client.dart';
import '../data/video_source.dart';
import '../domain/audio_clip.dart';
import '../domain/caption_style.dart';
import '../domain/history.dart';
import '../domain/media_clip.dart';
import '../domain/project.dart';
import '../domain/text_clip.dart';

class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key, this.projectId});

  final String? projectId;

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage> {
  Project project = Project();
  final history = History();
  final sessionFiles = <XFile>[];
  VideoPlayerController? player;
  Uint8List? imageBytes;
  String? selectedId;
  String selectedTrack = 'video';
  double playhead = 0;
  double pixelsPerSecond = 48;
  bool playing = false;
  bool exporting = false;
  double exportProgress = 0;
  String? jobId;
  String? exportError;
  String projectName = 'Untitled reel';
  bool loadingProject = false;
  String saveState = '';
  String? lastSaved;
  Timer? autosave;

  MediaClip? get selectedVideo {
    for (final clip in project.video) {
      if (clip.id == selectedId) return clip;
    }
    return project.video.isEmpty ? null : project.video.first;
  }

  void remember(XFile file) {
    if (sessionFiles.every((item) => item.path != file.path)) {
      sessionFiles.add(file);
    }
  }

  void checkpoint() => history.push(project);

  @override
  void initState() {
    super.initState();
    if (widget.projectId != null) {
      loadingProject = true;
      loadSaved();
      autosave = Timer.periodic(const Duration(seconds: 4), (_) => saveIfNeeded());
    }
  }

  Future<void> loadSaved() async {
    try {
      final loaded = await ProjectStore().load(widget.projectId!);
      if (!mounted) return;
      project = loaded.project;
      projectName = loaded.name;
      lastSaved = project.encode();
      setState(() => loadingProject = false);
      await showPlayhead();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        loadingProject = false;
        exportError = '$error';
      });
    }
  }

  Future<void> saveIfNeeded() async {
    final id = widget.projectId;
    if (id == null || loadingProject) return;
    final encoded = project.encode();
    if (encoded == lastSaved) return;
    setState(() => saveState = 'Saving…');
    try {
      await ProjectStore().save(id, projectName, project);
      lastSaved = encoded;
      if (mounted) setState(() => saveState = 'Saved');
    } catch (error) {
      if (mounted) setState(() => saveState = 'Save failed');
    }
  }

  void toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> addVideo() async {
    final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (file == null) return;
    final probe = openVideo(file);
    try {
      await probe.initialize();
      final length = probe.value.duration.inMilliseconds / 1000;
      if (length < 0.2) {
        toast('This video is too short to edit.');
        return;
      }
      checkpoint();
      remember(file);
      final clip = MediaClip(
        file: file,
        kind: MediaKind.video,
        sourceLength: length,
        duration: length,
      );
      project.video.add(clip);
      project.packVideoTrack();
      selectedId = clip.id;
      selectedTrack = 'video';
      await showPlayhead();
    } catch (_) {
      toast('This video format can’t be opened. Try MP4.');
    } finally {
      await probe.dispose();
    }
  }

  Future<void> addImage() async {
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final file = XFile.fromData(bytes, name: picked.name, mimeType: 'image/*');
    checkpoint();
    remember(file);
    final clip = MediaClip(
      file: file,
      kind: MediaKind.image,
      sourceLength: 3,
      duration: 3,
    );
    project.video.add(clip);
    project.packVideoTrack();
    selectedId = clip.id;
    selectedTrack = 'video';
    await showPlayhead();
  }

  Future<void> addMusic() async {
    final picked = await FilePicker.pickFile(type: FileType.audio);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final file = XFile.fromData(bytes, name: picked.name, mimeType: 'audio/*');
    checkpoint();
    remember(file);
    project.music.add(
      AudioClip(
        file: file,
        role: AudioRole.music,
        sourceLength: project.duration == 0 ? 8 : project.duration,
        duration: project.duration == 0 ? 8 : project.duration,
        loop: true,
        fadeIn: 0.4,
        fadeOut: 0.6,
        duckUnderVoice: true,
        volume: 0.35,
      ),
    );
    setState(() {});
  }

  void addCaption() {
    checkpoint();
    final clip = TextClip(
      text: 'Caption',
      timelineStart: playhead,
      duration: 2,
    );
    project.text.add(clip);
    selectedId = clip.id;
    selectedTrack = 'text';
    setState(() {});
  }

  Future<void> showPlayhead() async {
    final clip = clipAt(playhead);
    await player?.dispose();
    player = null;
    imageBytes = null;
    if (clip == null) {
      setState(() {});
      return;
    }
    if (clip.kind == MediaKind.image) {
      imageBytes = await clip.file.readAsBytes();
      setState(() {});
      return;
    }
    final next = openVideo(clip.file);
    await next.initialize();
    final local = clip.sourceStart + (playhead - clip.timelineStart) * clip.speed;
    await next.seekTo(Duration(milliseconds: (local * 1000).round()));
    await next.setVolume(clip.volume.clamp(0, 1));
    await next.setPlaybackSpeed(clip.speed);
    if (playing) await next.play();
    setState(() => player = next);
  }

  MediaClip? clipAt(double time) {
    for (final clip in project.video) {
      if (time >= clip.timelineStart && time < clip.timelineStart + clip.duration) {
        return clip;
      }
    }
    return project.video.isEmpty ? null : project.video.last;
  }

  Future<void> togglePlay() async {
    playing = !playing;
    if (playing) {
      await player?.play();
      tick();
    } else {
      await player?.pause();
    }
    setState(() {});
  }

  Future<void> tick() async {
    while (playing && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!playing) break;
      playhead += 0.08;
      if (playhead >= project.duration) {
        playhead = 0;
        playing = false;
      }
      await showPlayhead();
    }
  }

  void split() {
    final clip = clipAt(playhead);
    if (clip == null) return;
    final local = playhead - clip.timelineStart;
    if (local < 0.2 || clip.duration - local < 0.2) {
      toast('Move the playhead inside a clip to split.');
      return;
    }
    checkpoint();
    final second = clip.duplicate()
      ..timelineStart = playhead
      ..duration = clip.duration - local
      ..sourceStart = clip.kind == MediaKind.image
          ? 0
          : clip.sourceStart + local * clip.speed;
    clip.duration = local;
    final index = project.video.indexOf(clip);
    project.video.insert(index + 1, second);
    project.packVideoTrack();
    selectedId = second.id;
    setState(() {});
  }

  void duplicateSelected() {
    final clip = selectedVideo;
    if (clip == null || selectedTrack != 'video') return;
    checkpoint();
    final copy = clip.duplicate();
    project.video.add(copy);
    project.packVideoTrack();
    selectedId = copy.id;
    setState(() {});
  }

  void deleteSelected() {
    checkpoint();
    if (selectedTrack == 'video') {
      project.video.removeWhere((clip) => clip.id == selectedId);
      project.packVideoTrack();
    } else if (selectedTrack == 'text') {
      project.text.removeWhere((clip) => clip.id == selectedId);
    } else if (selectedTrack == 'music') {
      project.music.removeWhere((clip) => clip.id == selectedId);
    }
    selectedId = null;
    showPlayhead();
  }

  void undo() {
    final restored = history.undo(project);
    if (restored == null) return;
    project = restored;
    showPlayhead();
  }

  void redo() {
    final restored = history.redo(project);
    if (restored == null) return;
    project = restored;
    showPlayhead();
  }

  Future<void> export() async {
    setState(() {
      exporting = true;
      exportProgress = 0;
      exportError = null;
    });
    final client = ExportClient(
      apiBase: ref.read(apiBaseProvider),
      authToken: await currentIdToken(),
    );
    try {
      final started = await client.start(project);
      jobId = started.id;
      final done = await client.waitFor(
        started.id,
        onProgress: (job) {
          if (mounted) setState(() => exportProgress = job.progress);
        },
      );
      if (!mounted) return;
      if (done.status == 'cancelled') {
        toast('Export cancelled');
        return;
      }
      if (!done.isDone || done.url == null) {
        throw Exception(done.error ?? 'Export failed');
      }
      final url = client.videoUrl(done.url!);
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Your video is ready'),
          actions: [
            FilledButton(
              onPressed: () =>
                  launchUrl(url, mode: LaunchMode.externalApplication),
              child: const Text('Open video'),
            ),
          ],
        ),
      );
    } catch (error) {
      setState(() => exportError = '$error');
      toast('Export failed: $error');
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Future<void> cancelExport() async {
    final id = jobId;
    if (id == null) return;
    await ExportClient(
      apiBase: ref.read(apiBaseProvider),
      authToken: await currentIdToken(),
    ).cancel(id);
  }

  Future<String?> currentIdToken() async {
    if (Firebase.apps.isEmpty) return null;
    return FirebaseAuth.instance.currentUser?.getIdToken();
  }

  @override
  void dispose() {
    autosave?.cancel();
    if (widget.projectId != null) {
      saveIfNeeded();
    }
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loadingProject) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: widget.projectId == null
            ? null
            : IconButton(
                tooltip: 'Back to reels',
                onPressed: () async {
                  await saveIfNeeded();
                  if (context.mounted) context.go('/');
                },
                icon: const Icon(Icons.arrow_back),
              ),
        title: Text(widget.projectId == null ? 'Reel Studio' : projectName),
        actions: [
          if (saveState.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(child: Text(saveState)),
            ),
          IconButton(
            tooltip: 'Undo',
            onPressed: history.canUndo ? undo : null,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: history.canRedo ? redo : null,
            icon: const Icon(Icons.redo),
          ),
          DropdownButton<String>(
            value: project.ratio,
            items: [
              for (final ratio in aspectRatios.keys)
                DropdownMenuItem(value: ratio, child: Text(ratio)),
            ],
            onChanged: (ratio) => setState(() => project.ratio = ratio!),
          ),
          const SizedBox(width: 8),
          DropdownButton<String>(
            value: project.resolution,
            items: [
              for (final resolution in exportResolutions)
                DropdownMenuItem(value: resolution, child: Text(resolution)),
            ],
            onChanged: (resolution) =>
                setState(() => project.resolution = resolution!),
          ),
          const SizedBox(width: 8),
          if (exporting)
            TextButton(onPressed: cancelExport, child: const Text('Cancel')),
          FilledButton(
            onPressed: project.video.isEmpty || exporting ? null : export,
            child: Text(exporting ? 'Exporting…' : 'Export'),
          ),
          if (exportError != null)
            TextButton(onPressed: export, child: const Text('Retry')),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          if (exporting) LinearProgressIndicator(value: exportProgress),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth > 800;
                final panes = [
                  Expanded(flex: 3, child: preview()),
                  SizedBox(
                    width: wide ? 280 : constraints.maxWidth,
                    height: wide ? null : 180,
                    child: inspector(),
                  ),
                ];
                return wide
                    ? Row(children: panes)
                    : Column(children: panes);
              },
            ),
          ),
          toolbar(),
          SizedBox(height: 168, child: timeline()),
        ],
      ),
    );
  }

  Widget preview() {
    final clip = clipAt(playhead);
    if (clip == null) {
      return const Center(child: Text('Add a video or image to start editing'));
    }
    Widget media;
    if (clip.kind == MediaKind.image) {
      media = imageBytes == null
          ? const Center(child: CircularProgressIndicator())
          : Image.memory(imageBytes!, fit: BoxFit.cover);
    } else if (player == null) {
      media = const Center(child: CircularProgressIndicator());
    } else {
      media = FittedBox(
        fit: BoxFit.cover,
        child: SizedBox.fromSize(
          size: player!.value.size,
          child: VideoPlayer(player!),
        ),
      );
    }
    final caption = project.text.cast<TextClip?>().firstWhere(
          (item) =>
              item != null &&
              playhead >= item.timelineStart &&
              playhead < item.timelineStart + item.duration,
          orElse: () => null,
        );
    return Center(
      child: AspectRatio(
        aspectRatio: project.aspectRatio,
        child: ClipRect(
          child: GestureDetector(
            onScaleUpdate: (details) {
              checkpoint();
              setState(() {
                clip.zoom = (clip.zoom * details.scale).clamp(1, 3);
                clip.x = (clip.x + details.focalPointDelta.dx / 300).clamp(0, 1);
                clip.y = (clip.y + details.focalPointDelta.dy / 300).clamp(0, 1);
              });
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..rotateZ(clip.rotate * 3.1415926535 / 180)
                    ..scaleByDouble(
                      clip.flipH ? -clip.zoom : clip.zoom,
                      clip.flipV ? -clip.zoom : clip.zoom,
                      1,
                      1,
                    ),
                  child: media,
                ),
                if (clip.source != null)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        clip.source!.credit,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11, color: Colors.white70),
                      ),
                    ),
                  ),
                if (caption != null)
                  Align(
                    alignment: caption.style.position == 'top'
                        ? const Alignment(0, -0.7)
                        : caption.style.position == 'center'
                            ? Alignment.center
                            : const Alignment(0, 0.7),
                    child: Text(
                      caption.text,
                      textAlign: TextAlign.center,
                      textDirection: _isRtl(caption.text)
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      style: TextStyle(
                        fontSize: caption.style.fontSize / 2,
                        fontWeight: FontWeight.w800,
                        color: _parseColor(caption.style.color),
                        shadows: const [
                          Shadow(blurRadius: 6, color: Colors.black),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget inspector() {
    final video = selectedTrack == 'video' ? selectedVideo : null;
    TextClip? text;
    for (final clip in project.text) {
      if (clip.id == selectedId) text = clip;
    }
    AudioClip? music;
    for (final clip in project.music) {
      if (clip.id == selectedId) music = clip;
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (video != null) ...[
          Text('Speed ${video.speed.toStringAsFixed(1)}x'),
          Slider(
            value: video.speed,
            min: 0.5,
            max: 2,
            onChanged: (value) => setState(() => video.speed = value),
          ),
          Text('Volume ${video.volume.toStringAsFixed(2)}'),
          Slider(
            value: video.volume,
            min: 0,
            max: 1,
            onChanged: (value) => setState(() => video.volume = value),
          ),
          DropdownButton<TransitionType>(
            value: video.transition,
            items: [
              for (final transition in TransitionType.values)
                DropdownMenuItem(
                  value: transition,
                  child: Text(transition.name),
                ),
            ],
            onChanged: (value) => setState(() => video.transition = value!),
          ),
          if (video.kind == MediaKind.image)
            DropdownButton<String>(
              value: video.motion,
              items: const [
                DropdownMenuItem(value: 'none', child: Text('No motion')),
                DropdownMenuItem(value: 'zoom', child: Text('Slow zoom')),
                DropdownMenuItem(value: 'pan', child: Text('Pan')),
              ],
              onChanged: (value) => setState(() => video.motion = value ?? 'none'),
            ),
          Wrap(
            children: [
              TextButton(
                onPressed: () => setState(() => video.rotate = (video.rotate + 90) % 360),
                child: const Text('Rotate'),
              ),
              TextButton(
                onPressed: () => setState(() => video.flipH = !video.flipH),
                child: const Text('Flip H'),
              ),
              TextButton(
                onPressed: () => setState(() => video.flipV = !video.flipV),
                child: const Text('Flip V'),
              ),
            ],
          ),
        ],
        if (text != null) ...[
          TextFormField(
            initialValue: text.text,
            decoration: const InputDecoration(labelText: 'Caption'),
            onChanged: (value) => setState(() => text!.text = value),
          ),
          DropdownButton<String>(
            value: captionPresets.containsKey(text.style.preset)
                ? text.style.preset
                : 'highlight',
            items: [
              for (final entry in captionPresets.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (preset) => setState(
              () => text!.style = text.style.copyWith(preset: preset),
            ),
          ),
          DropdownButton<String>(
            value: text.style.font,
            items: [
              for (final font in captionFonts)
                DropdownMenuItem(value: font, child: Text(font)),
            ],
            onChanged: (font) =>
                setState(() => text!.style = text.style.copyWith(font: font)),
          ),
          DropdownButton<String>(
            value: text.style.position,
            items: [
              for (final position in captionPositions)
                DropdownMenuItem(value: position, child: Text(position)),
            ],
            onChanged: (position) => setState(
              () => text!.style = text.style.copyWith(position: position),
            ),
          ),
        ],
        if (music != null) ...[
          Text('Music volume ${music.volume.toStringAsFixed(2)}'),
          Slider(
            value: music.volume,
            min: 0,
            max: 1,
            onChanged: (value) => setState(() => music!.volume = value),
          ),
          SwitchListTile(
            title: const Text('Loop'),
            value: music.loop,
            onChanged: (value) => setState(() => music!.loop = value),
          ),
          SwitchListTile(
            title: const Text('Lower under voice'),
            value: music.duckUnderVoice,
            onChanged: (value) => setState(() => music!.duckUnderVoice = value),
          ),
        ],
      ],
    );
  }

  Widget toolbar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Wrap(
        spacing: 4,
        children: [
          IconButton(
            tooltip: playing ? 'Pause' : 'Play',
            onPressed: project.video.isEmpty ? null : togglePlay,
            icon: Icon(playing ? Icons.pause : Icons.play_arrow),
          ),
          IconButton(tooltip: 'Split', onPressed: split, icon: const Icon(Icons.content_cut)),
          IconButton(tooltip: 'Duplicate', onPressed: duplicateSelected, icon: const Icon(Icons.copy)),
          IconButton(tooltip: 'Delete', onPressed: deleteSelected, icon: const Icon(Icons.delete)),
          TextButton(onPressed: addVideo, child: const Text('Add video')),
          TextButton(onPressed: addImage, child: const Text('Add image')),
          TextButton(onPressed: addCaption, child: const Text('Add caption')),
          TextButton(onPressed: addMusic, child: const Text('Add music')),
        ],
      ),
    );
  }

  Widget timeline() {
    final width = (project.duration + 2) * pixelsPerSecond;
    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) {
          setState(() {
            pixelsPerSecond =
                (pixelsPerSecond - event.scrollDelta.dy * 0.1).clamp(16, 160);
          });
        }
      },
      child: GestureDetector(
        onTapDown: (details) {
          playhead = (details.localPosition.dx / pixelsPerSecond)
              .clamp(0, project.duration);
          showPlayhead();
        },
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width < 400 ? 400 : width,
            child: Column(
              children: [
                trackRow('Video', project.video.map(videoBlock)),
                trackRow(
                  'Text',
                  project.text.map(
                    (clip) => block(
                      clip.id,
                      'text',
                      clip.timelineStart,
                      clip.duration,
                      clip.text,
                      Colors.teal,
                    ),
                  ),
                ),
                trackRow(
                  'Voice',
                  project.voice.map(
                    (clip) => block(
                      clip.id,
                      'voice',
                      clip.timelineStart,
                      clip.duration,
                      'Voice',
                      Colors.orange,
                    ),
                  ),
                ),
                trackRow(
                  'Music',
                  project.music.map(
                    (clip) => block(
                      clip.id,
                      'music',
                      clip.timelineStart,
                      clip.duration,
                      'Music',
                      Colors.purple,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget trackRow(String label, Iterable<Widget> children) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          SizedBox(width: 56, child: Text(label, style: const TextStyle(fontSize: 12))),
          Expanded(child: Stack(children: [...children, playheadLine()])),
        ],
      ),
    );
  }

  Widget playheadLine() {
    return Positioned(
      left: playhead * pixelsPerSecond,
      top: 0,
      bottom: 0,
      child: Container(width: 2, color: Colors.redAccent),
    );
  }

  Widget videoBlock(MediaClip clip) => block(
        clip.id,
        'video',
        clip.timelineStart,
        clip.duration,
        clip.kind == MediaKind.image ? 'Image' : 'Video',
        Colors.indigo,
        onTrim: (dx, left) {
          final delta = dx / pixelsPerSecond;
          setState(() {
            if (left) {
              final next = (clip.duration - delta).clamp(0.2, clip.sourceLength);
              clip.sourceStart += clip.duration - next;
              clip.duration = next;
            } else {
              clip.duration = (clip.duration + delta).clamp(0.2, clip.sourceLength);
            }
            project.packVideoTrack();
          });
        },
        onMove: (dx) {
          final snaps = <double>[0, playhead];
          for (final other in project.video) {
            snaps.add(other.timelineStart);
            snaps.add(other.timelineStart + other.duration);
          }
          setState(() {
            clip.timelineStart = Project.snap(
              (clip.timelineStart + dx / pixelsPerSecond).clamp(0, 600),
              snaps,
            );
          });
        },
      );

  Widget block(
    String id,
    String track,
    double start,
    double duration,
    String label,
    Color color, {
    void Function(double dx)? onMove,
    void Function(double dx, bool left)? onTrim,
  }) {
    return Positioned(
      left: start * pixelsPerSecond,
      width: duration * pixelsPerSecond,
      top: 4,
      bottom: 4,
      child: GestureDetector(
        onTap: () => setState(() {
          selectedId = id;
          selectedTrack = track;
        }),
        onHorizontalDragStart: (_) => checkpoint(),
        onHorizontalDragUpdate: (details) => onMove?.call(details.delta.dx),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selectedId == id ? color : color.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              if (onTrim != null)
                GestureDetector(
                  onHorizontalDragUpdate: (details) =>
                      onTrim(details.delta.dx, true),
                  child: const SizedBox(width: 8, child: ColoredBox(color: Colors.white24)),
                ),
              Expanded(
                child: Center(
                  child: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                ),
              ),
              if (onTrim != null)
                GestureDetector(
                  onHorizontalDragUpdate: (details) =>
                      onTrim(details.delta.dx, false),
                  child: const SizedBox(width: 8, child: ColoredBox(color: Colors.white24)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

bool _isRtl(String text) =>
    text.runes.any((rune) => rune >= 0x0590 && rune <= 0x08FF);

Color _parseColor(String hex) {
  final value = hex.replaceAll('#', '');
  return Color(int.parse('FF$value', radix: 16));
}
