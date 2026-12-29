import 'package:image_picker/image_picker.dart';

import 'ids.dart';

enum MediaKind { video, image }

enum TransitionType { cut, fade, crossfade, slide }

class AssetSource {
  const AssetSource({
    required this.provider,
    this.url = '',
    this.pageUrl = '',
    this.author = '',
    this.license = '',
    this.licenseUrl = '',
    this.title = '',
  });

  final String provider;
  final String url;
  final String pageUrl;
  final String author;
  final String license;
  final String licenseUrl;
  final String title;

  String get credit {
    final who = author.isEmpty ? provider : author;
    final terms = license.isEmpty ? provider : license;
    return '$who · $terms';
  }

  Map<String, dynamic> toJson() => {
        'provider': provider,
        'url': url,
        'pageUrl': pageUrl,
        'author': author,
        'license': license,
        'licenseUrl': licenseUrl,
        'title': title,
      };

  factory AssetSource.fromJson(Map<String, dynamic> json) => AssetSource(
        provider: json['provider'] as String? ?? 'upload',
        url: json['url'] as String? ?? '',
        pageUrl: json['pageUrl'] as String? ?? '',
        author: json['author'] as String? ?? '',
        license: json['license'] as String? ?? '',
        licenseUrl: json['licenseUrl'] as String? ?? '',
        title: json['title'] as String? ?? '',
      );
}

class MediaClip {
  MediaClip({
    String? id,
    required this.file,
    required this.kind,
    required this.sourceLength,
    this.source,
    this.timelineStart = 0,
    double? duration,
    this.sourceStart = 0,
    this.speed = 1,
    this.zoom = 1,
    this.x = 0.5,
    this.y = 0.5,
    this.rotate = 0,
    this.flipH = false,
    this.flipV = false,
    this.volume = 1,
    this.transition = TransitionType.cut,
    this.motion = 'none',
  })  : id = id ?? newId('clip'),
        duration = duration ??
            (kind == MediaKind.image ? 3 : sourceLength / speed);

  final String id;
  final XFile file;
  final MediaKind kind;
  final double sourceLength;
  final AssetSource? source;
  double timelineStart;
  double duration;
  double sourceStart;
  double speed;
  double zoom;
  double x;
  double y;
  int rotate;
  bool flipH;
  bool flipV;
  double volume;
  TransitionType transition;
  String motion;

  double get sourceEnd =>
      kind == MediaKind.image ? sourceLength : sourceStart + duration * speed;

  MediaClip copy() => MediaClip(
        id: id,
        file: file,
        kind: kind,
        sourceLength: sourceLength,
        timelineStart: timelineStart,
        duration: duration,
        sourceStart: sourceStart,
        speed: speed,
        zoom: zoom,
        x: x,
        y: y,
        rotate: rotate,
        flipH: flipH,
        flipV: flipV,
        volume: volume,
        transition: transition,
        motion: motion,
        source: source,
      );

  MediaClip duplicate() => MediaClip(
        file: file,
        kind: kind,
        sourceLength: sourceLength,
        source: source,
        timelineStart: timelineStart + duration,
        duration: duration,
        sourceStart: sourceStart,
        speed: speed,
        zoom: zoom,
        x: x,
        y: y,
        rotate: rotate,
        flipH: flipH,
        flipV: flipV,
        volume: volume,
        transition: transition,
        motion: motion,
      );

  Map<String, dynamic> toJson(int fileIndex) => {
        'id': id,
        'kind': kind.name,
        'file': fileIndex,
        'timelineStart': timelineStart,
        'duration': duration,
        'sourceStart': sourceStart,
        'sourceLength': sourceLength,
        'speed': speed,
        'zoom': zoom,
        'x': x,
        'y': y,
        'rotate': rotate,
        'flipH': flipH,
        'flipV': flipV,
        'volume': volume,
        'transition': transition.name,
        'motion': motion,
        if (source != null) 'source': source!.toJson(),
      };
}
