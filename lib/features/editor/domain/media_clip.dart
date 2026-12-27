import 'package:image_picker/image_picker.dart';

import 'ids.dart';

enum MediaKind { video, image }

enum TransitionType { cut, fade, crossfade, slide }

class MediaClip {
  MediaClip({
    String? id,
    required this.file,
    required this.kind,
    required this.sourceLength,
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
  })  : id = id ?? newId('clip'),
        duration = duration ??
            (kind == MediaKind.image ? 3 : sourceLength / speed);

  final String id;
  final XFile file;
  final MediaKind kind;
  final double sourceLength;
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
      );

  MediaClip duplicate() => MediaClip(
        file: file,
        kind: kind,
        sourceLength: sourceLength,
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
      };
}
