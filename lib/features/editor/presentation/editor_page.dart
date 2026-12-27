import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../app.dart';
import '../../../core/config.dart';
import '../data/export_client.dart';
import '../data/video_source.dart';
import '../domain/clip.dart';
import '../domain/project.dart';

class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key});

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage> {
  final project = Project();
  VideoPlayerController? player;
  VoidCallback? _playerListener;
  int sel = 0;
  bool busy = false;

  List<Clip> get clips => project.clips;
  Clip? get clip => clips.isEmpty ? null : clips[sel];

  void toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> add() async {
    final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (file == null) return;
    final probe = openVideo(file);
    try {
      await probe.initialize();
      final seconds = probe.value.duration.inMilliseconds / 1000;
      if (seconds < 0.2) {
        toast('This video is too short to edit.');
        return;
      }
      clips.add(Clip(file: file, length: seconds));
      await select(clips.length - 1);
    } catch (_) {
      toast('This video format can’t be opened. Try MP4.');
    } finally {
      await probe.dispose();
    }
  }

  Future<void> select(int index) async {
    await _detachPlayer();
    if (clips.isEmpty) {
      sel = 0;
      if (mounted) setState(() {});
      return;
    }
    sel = index.clamp(0, clips.length - 1);
    if (mounted) setState(() {});
    final current = clips[sel];
    final next = openVideo(current.file);
    await next.initialize();
    if (!mounted || clips.isEmpty || clips[sel] != current) {
      await next.dispose();
      return;
    }
    void listener() {
      if (next.value.isPlaying &&
          next.value.position.inMilliseconds >= current.end * 1000) {
        seek(next, current.start);
      }
    }

    next.addListener(listener);
    _playerListener = listener;
    await seek(next, current.start);
    if (!mounted) {
      await next.dispose();
      return;
    }
    setState(() => player = next);
  }

  Future<void> _detachPlayer() async {
    final old = player;
    final listener = _playerListener;
    player = null;
    _playerListener = null;
    if (old != null && listener != null) {
      old.removeListener(listener);
    }
    await old?.dispose();
  }

  Future<void> seek(VideoPlayerController controller, double seconds) =>
      controller.seekTo(Duration(milliseconds: (seconds * 1000).round()));

  Future<void> togglePlay() async {
    final currentPlayer = player;
    final current = clip;
    if (currentPlayer == null || current == null) return;
    if (currentPlayer.value.isPlaying) {
      await currentPlayer.pause();
    } else {
      await currentPlayer.setVolume(current.mute ? 0 : 1);
      await currentPlayer.setPlaybackSpeed(current.speed);
      await seek(currentPlayer, current.start);
      await currentPlayer.play();
    }
    setState(() {});
  }

  void split() {
    final current = clip;
    final currentPlayer = player;
    if (current == null || currentPlayer == null) return;
    final at = currentPlayer.value.position.inMilliseconds / 1000;
    if (at <= current.start + .2 || at >= current.end - .2) {
      toast('Play, then pause where you want to cut.');
      return;
    }
    final second = current.copy()
      ..start = at
      ..end = current.end
      ..caption = '';
    current.end = at;
    clips.insert(sel + 1, second);
    select(sel);
  }

  void move(int delta) {
    final next = sel + delta;
    if (next < 0 || next >= clips.length) return;
    clips.insert(next, clips.removeAt(sel));
    setState(() => sel = next);
  }

  void remove() {
    clips.removeAt(sel);
    select(sel >= clips.length && sel > 0 ? sel - 1 : sel);
  }

  Future<void> export() async {
    setState(() => busy = true);
    try {
      final url = await ExportClient(apiBase: ref.read(apiBaseProvider)).render(project);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Your video is ready'),
          actions: [
            FilledButton(
              onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
              child: const Text('Open video'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) toast('Export failed: $error');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget preview() {
    final current = clip;
    final currentPlayer = player;
    if (current == null) {
      return const Center(child: Text('Add a video to start editing'));
    }
    if (currentPlayer == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final alignment = Alignment(current.x * 2 - 1, current.y * 2 - 1);
    return Center(
      child: AspectRatio(
        aspectRatio: project.aspectRatio,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Transform.scale(
                scale: current.zoom,
                alignment: alignment,
                child: FittedBox(
                  fit: BoxFit.cover,
                  alignment: alignment,
                  child: SizedBox.fromSize(
                    size: currentPlayer.value.size,
                    child: VideoPlayer(currentPlayer),
                  ),
                ),
              ),
              Align(
                alignment: const Alignment(0, .7),
                child: Text(
                  current.caption,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    shadows: [Shadow(blurRadius: 6, color: Colors.black)],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) =>
      Row(
        children: [
          SizedBox(width: 90, child: Text(label)),
          Expanded(
            child: Slider(
              value: value,
              min: min,
              max: max,
              onChanged: (next) => setState(() => onChanged(next)),
            ),
          ),
        ],
      );

  Widget tools() {
    final current = clip;
    if (current == null) return const SizedBox();
    return ListView(
      key: ObjectKey(current),
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          children: [
            IconButton(
              tooltip: 'Play or pause',
              onPressed: player == null ? null : togglePlay,
              icon: Icon(
                player?.value.isPlaying == true ? Icons.pause : Icons.play_arrow,
              ),
            ),
            IconButton(
              tooltip: 'Split here',
              onPressed: player == null ? null : split,
              icon: const Icon(Icons.content_cut),
            ),
            IconButton(
              tooltip: 'Move earlier',
              onPressed: () => move(-1),
              icon: const Icon(Icons.arrow_back),
            ),
            IconButton(
              tooltip: 'Move later',
              onPressed: () => move(1),
              icon: const Icon(Icons.arrow_forward),
            ),
            IconButton(
              tooltip: 'Mute',
              onPressed: () {
                setState(() => current.mute = !current.mute);
                player?.setVolume(current.mute ? 0 : 1);
              },
              icon: Icon(current.mute ? Icons.volume_off : Icons.volume_up),
            ),
            IconButton(
              tooltip: 'Delete clip',
              onPressed: remove,
              icon: const Icon(Icons.delete),
            ),
          ],
        ),
        Text(
          'Trim: ${current.start.toStringAsFixed(1)} s to ${current.end.toStringAsFixed(1)} s',
        ),
        RangeSlider(
          values: RangeValues(current.start, current.end),
          max: current.length,
          onChanged: (values) {
            if (values.end - values.start < .2) return;
            final moved =
                values.start != current.start ? values.start : values.end;
            setState(() {
              current.start = values.start;
              current.end = values.end;
            });
            if (player != null) seek(player!, moved);
          },
        ),
        slider('Speed ${current.speed.toStringAsFixed(1)}x', current.speed, .5, 2,
            (value) {
          current.speed = value;
          player?.setPlaybackSpeed(value);
        }),
        slider('Crop zoom', current.zoom, 1, 3, (value) => current.zoom = value),
        slider('Left–right', current.x, 0, 1, (value) => current.x = value),
        slider('Up–down', current.y, 0, 1, (value) => current.y = value),
        TextFormField(
          initialValue: current.caption,
          decoration: const InputDecoration(labelText: 'Caption'),
          onChanged: (value) => setState(() => current.caption = value),
        ),
      ],
    );
  }

  @override
  void dispose() {
    final current = player;
    final listener = _playerListener;
    if (current != null && listener != null) {
      current.removeListener(listener);
    }
    current?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 800;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reel Studio'),
        actions: [
          DropdownButton<String>(
            value: project.ratio,
            items: [
              for (final ratio in aspectRatios.keys)
                DropdownMenuItem(value: ratio, child: Text(ratio)),
            ],
            onChanged: (ratio) => setState(() => project.ratio = ratio!),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: clips.isEmpty || busy ? null : export,
            child: Text(busy ? 'Exporting…' : 'Export'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Flex(
                direction: wide ? Axis.horizontal : Axis.vertical,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: preview(),
                    ),
                  ),
                  Expanded(child: tools()),
                ],
              ),
            ),
            SizedBox(
              height: 64,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(8),
                children: [
                  for (var i = 0; i < clips.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                          'Clip ${i + 1}: ${clips[i].outputDuration.toStringAsFixed(1)} s',
                        ),
                        selected: i == sel,
                        onSelected: (_) => select(i),
                      ),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add),
                    label: const Text('Add video'),
                    onPressed: add,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
