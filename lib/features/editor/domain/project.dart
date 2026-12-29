import 'dart:convert';

import 'package:image_picker/image_picker.dart';

import '../../../core/config.dart';
import 'audio_clip.dart';
import 'caption_style.dart';
import 'media_clip.dart';
import 'text_clip.dart';

class Project {
  Project({
    this.version = projectVersion,
    this.ratio = '9:16',
    this.resolution = '720p',
    List<MediaClip>? video,
    List<TextClip>? text,
    List<AudioClip>? voice,
    List<AudioClip>? music,
  })  : video = video ?? <MediaClip>[],
        text = text ?? <TextClip>[],
        voice = voice ?? <AudioClip>[],
        music = music ?? <AudioClip>[];

  int version;
  String ratio;
  String resolution;
  final List<MediaClip> video;
  final List<TextClip> text;
  final List<AudioClip> voice;
  final List<AudioClip> music;

  double get aspectRatio => aspectRatios[ratio] ?? aspectRatios['9:16']!;

  double get duration {
    var end = 0.0;
    for (final clip in video) {
      end = end < clip.timelineStart + clip.duration
          ? clip.timelineStart + clip.duration
          : end;
    }
    for (final clip in text) {
      end = end < clip.timelineStart + clip.duration
          ? clip.timelineStart + clip.duration
          : end;
    }
    for (final clip in [...voice, ...music]) {
      end = end < clip.timelineStart + clip.duration
          ? clip.timelineStart + clip.duration
          : end;
    }
    return end;
  }

  Project copy() => Project.fromJson(toJson(), files: collectFiles());

  List<XFile> collectFiles() {
    final files = <XFile>[];
    void add(XFile file) {
      if (files.any((item) => identical(item, file))) return;
      if (file.path.isNotEmpty &&
          files.any((item) => item.path == file.path)) {
        return;
      }
      files.add(file);
    }

    for (final clip in video) {
      add(clip.file);
    }
    for (final clip in [...voice, ...music]) {
      add(clip.file);
    }
    return files;
  }

  int _indexOf(List<XFile> files, XFile file) {
    final byIdentity = files.indexWhere((item) => identical(item, file));
    if (byIdentity >= 0) return byIdentity;
    return files.indexWhere(
      (item) => item.path.isNotEmpty && item.path == file.path,
    );
  }

  Map<String, dynamic> toJson() {
    final files = collectFiles();
    return {
      'version': version,
      'ratio': ratio,
      'resolution': resolution,
      'video': [for (final clip in video) clip.toJson(_indexOf(files, clip.file))],
      'text': [for (final clip in text) clip.toJson()],
      'voice': [for (final clip in voice) clip.toJson(_indexOf(files, clip.file))],
      'music': [for (final clip in music) clip.toJson(_indexOf(files, clip.file))],
    };
  }

  String encode() => jsonEncode(toJson());

  ExportPayload toExportPayload() =>
      ExportPayload(project: toJson(), files: collectFiles());

  factory Project.fromJson(
    Map<String, dynamic> json, {
    required List<XFile> files,
  }) {
    XFile fileAt(int index) => files[index];
    return Project(
      version: json['version'] as int? ?? projectVersion,
      ratio: json['ratio'] as String? ?? '9:16',
      resolution: json['resolution'] as String? ?? '720p',
      video: [
        for (final item in (json['video'] as List? ?? const []))
          MediaClip(
            id: item['id'] as String?,
            file: fileAt(item['file'] as int),
            kind: (item['kind'] as String? ?? 'video') == 'image'
                ? MediaKind.image
                : MediaKind.video,
            sourceLength: (item['sourceLength'] as num?)?.toDouble() ??
                (item['duration'] as num).toDouble(),
            timelineStart: (item['timelineStart'] as num?)?.toDouble() ?? 0,
            duration: (item['duration'] as num).toDouble(),
            sourceStart: (item['sourceStart'] as num?)?.toDouble() ?? 0,
            speed: (item['speed'] as num?)?.toDouble() ?? 1,
            zoom: (item['zoom'] as num?)?.toDouble() ?? 1,
            x: (item['x'] as num?)?.toDouble() ?? 0.5,
            y: (item['y'] as num?)?.toDouble() ?? 0.5,
            rotate: item['rotate'] as int? ?? 0,
            flipH: item['flipH'] as bool? ?? false,
            flipV: item['flipV'] as bool? ?? false,
            volume: (item['volume'] as num?)?.toDouble() ?? 1,
            transition: TransitionType.values.firstWhere(
              (value) => value.name == (item['transition'] as String? ?? 'cut'),
              orElse: () => TransitionType.cut,
            ),
            motion: item['motion'] as String? ?? 'none',
            source: item['source'] is Map
                ? AssetSource.fromJson(
                    Map<String, dynamic>.from(item['source'] as Map),
                  )
                : null,
          ),
      ],
      text: [
        for (final item in (json['text'] as List? ?? const []))
          TextClip(
            id: item['id'] as String?,
            text: item['text'] as String? ?? '',
            timelineStart: (item['timelineStart'] as num?)?.toDouble() ?? 0,
            duration: (item['duration'] as num?)?.toDouble() ?? 2,
            style: CaptionStyle.fromJson(
              item['style'] as Map<String, dynamic>?,
            ),
            words: [
              for (final word in (item['words'] as List? ?? const []))
                TextWord.fromJson(Map<String, dynamic>.from(word as Map)),
            ],
          ),
      ],
      voice: [
        for (final item in (json['voice'] as List? ?? const []))
          _audioFromJson(item as Map, fileAt, AudioRole.voice),
      ],
      music: [
        for (final item in (json['music'] as List? ?? const []))
          _audioFromJson(item as Map, fileAt, AudioRole.music),
      ],
    );
  }

  static AudioClip _audioFromJson(
    Map item,
    XFile Function(int) fileAt,
    AudioRole role,
  ) =>
      AudioClip(
        id: item['id'] as String?,
        file: fileAt(item['file'] as int),
        role: role,
        sourceLength: (item['sourceLength'] as num?)?.toDouble() ??
            (item['duration'] as num).toDouble(),
        timelineStart: (item['timelineStart'] as num?)?.toDouble() ?? 0,
        duration: (item['duration'] as num).toDouble(),
        sourceStart: (item['sourceStart'] as num?)?.toDouble() ?? 0,
        volume: (item['volume'] as num?)?.toDouble() ?? 1,
        loop: item['loop'] as bool? ?? false,
        fadeIn: (item['fadeIn'] as num?)?.toDouble() ?? 0,
        fadeOut: (item['fadeOut'] as num?)?.toDouble() ?? 0,
        duckUnderVoice: item['duckUnderVoice'] as bool? ?? false,
      );

  void packVideoTrack() {
    video.sort((a, b) => a.timelineStart.compareTo(b.timelineStart));
    var t = 0.0;
    for (final clip in video) {
      clip.timelineStart = t;
      t += clip.duration;
    }
  }

  static double snap(double value, Iterable<double> points, {double threshold = 0.12}) {
    var best = value;
    var distance = threshold;
    for (final point in points) {
      final delta = (point - value).abs();
      if (delta < distance) {
        distance = delta;
        best = point;
      }
    }
    return best;
  }
}

class ExportPayload {
  const ExportPayload({required this.project, required this.files});

  final Map<String, dynamic> project;
  final List<XFile> files;
}
