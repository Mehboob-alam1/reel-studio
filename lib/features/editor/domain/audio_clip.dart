import 'package:image_picker/image_picker.dart';

import 'ids.dart';

enum AudioRole { voice, music }

class AudioClip {
  AudioClip({
    String? id,
    required this.file,
    required this.role,
    required this.sourceLength,
    this.timelineStart = 0,
    double? duration,
    this.sourceStart = 0,
    this.volume = 1,
    this.loop = false,
    this.fadeIn = 0,
    this.fadeOut = 0,
    this.duckUnderVoice = false,
  })  : id = id ?? newId(role.name),
        duration = duration ?? sourceLength;

  final String id;
  final XFile file;
  final AudioRole role;
  final double sourceLength;
  double timelineStart;
  double duration;
  double sourceStart;
  double volume;
  bool loop;
  double fadeIn;
  double fadeOut;
  bool duckUnderVoice;

  AudioClip copy() => AudioClip(
        id: id,
        file: file,
        role: role,
        sourceLength: sourceLength,
        timelineStart: timelineStart,
        duration: duration,
        sourceStart: sourceStart,
        volume: volume,
        loop: loop,
        fadeIn: fadeIn,
        fadeOut: fadeOut,
        duckUnderVoice: duckUnderVoice,
      );

  Map<String, dynamic> toJson(int fileIndex) => {
        'id': id,
        'file': fileIndex,
        'role': role.name,
        'timelineStart': timelineStart,
        'duration': duration,
        'sourceStart': sourceStart,
        'sourceLength': sourceLength,
        'volume': volume,
        'loop': loop,
        'fadeIn': fadeIn,
        'fadeOut': fadeOut,
        'duckUnderVoice': duckUnderVoice,
      };
}
