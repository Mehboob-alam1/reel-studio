import 'package:image_picker/image_picker.dart';

import '../../../core/config.dart';
import 'clip.dart';

class Project {
  Project({this.ratio = '9:16', List<Clip>? clips}) : clips = clips ?? <Clip>[];

  String ratio;
  final List<Clip> clips;

  double get aspectRatio => aspectRatios[ratio] ?? aspectRatios['9:16']!;

  /// Unique source files in first-seen order, plus clip JSON that indexes them.
  ExportPayload toExportPayload() {
    final files = <XFile>[];
    final clipJson = <Map<String, dynamic>>[];
    for (final clip in clips) {
      var index = files.indexWhere((file) => file.path == clip.file.path);
      if (index < 0) {
        files.add(clip.file);
        index = files.length - 1;
      }
      clipJson.add(clip.toJson(index));
    }
    return ExportPayload(
      project: {'ratio': ratio, 'clips': clipJson},
      files: files,
    );
  }
}

class ExportPayload {
  const ExportPayload({required this.project, required this.files});

  final Map<String, dynamic> project;
  final List<XFile> files;
}
