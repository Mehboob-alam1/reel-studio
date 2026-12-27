import 'package:image_picker/image_picker.dart';

import 'project.dart';

class _Snapshot {
  _Snapshot(this.json, this.files);
  final Map<String, dynamic> json;
  final List<XFile> files;
}

class History {
  final _past = <_Snapshot>[];
  final _future = <_Snapshot>[];

  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;

  void push(Project project) {
    _past.add(_Snapshot(project.toJson(), project.collectFiles()));
    _future.clear();
    if (_past.length > 80) _past.removeAt(0);
  }

  Project? undo(Project current) {
    if (_past.isEmpty) return null;
    _future.add(_Snapshot(current.toJson(), current.collectFiles()));
    final previous = _past.removeLast();
    return Project.fromJson(previous.json, files: previous.files);
  }

  Project? redo(Project current) {
    if (_future.isEmpty) return null;
    _past.add(_Snapshot(current.toJson(), current.collectFiles()));
    final next = _future.removeLast();
    return Project.fromJson(next.json, files: next.files);
  }
}
