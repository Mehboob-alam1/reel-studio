import 'package:image_picker/image_picker.dart';

class Clip {
  Clip({
    required this.file,
    required this.length,
    this.start = 0,
    double? end,
    this.speed = 1,
    this.zoom = 1,
    this.x = 0.5,
    this.y = 0.5,
    this.mute = false,
    this.caption = '',
  }) : end = end ?? length;

  final XFile file;
  final double length;
  double start;
  double end;
  double speed;
  double zoom;
  double x;
  double y;
  bool mute;
  String caption;

  double get outputDuration => (end - start) / speed;

  Clip copy() => Clip(
        file: file,
        length: length,
        start: start,
        end: end,
        speed: speed,
        zoom: zoom,
        x: x,
        y: y,
        mute: mute,
        caption: caption,
      );

  Map<String, dynamic> toJson(int fileIndex) => {
        'file': fileIndex,
        'start': start,
        'end': end,
        'speed': speed,
        'zoom': zoom,
        'x': x,
        'y': y,
        'mute': mute,
        'caption': caption,
      };
}
