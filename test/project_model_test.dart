import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:reel_studio/features/editor/domain/clip.dart';
import 'package:reel_studio/features/editor/domain/project.dart';

void main() {
  XFile file(String path) => XFile(path, name: path.split('/').last);

  test('clip defaults end to the source length', () {
    final clip = Clip(file: file('/tmp/a.mp4'), length: 8);
    expect(clip.start, 0);
    expect(clip.end, 8);
    expect(clip.outputDuration, 8);
  });

  test('output duration accounts for speed', () {
    final clip = Clip(file: file('/tmp/a.mp4'), length: 8, start: 1, end: 5)
      ..speed = 2;
    expect(clip.outputDuration, 2);
  });

  test('export payload reuses file indexes after a split', () {
    final source = file('/tmp/a.mp4');
    final project = Project(
      ratio: '9:16',
      clips: [
        Clip(file: source, length: 10, start: 0, end: 4),
        Clip(file: source, length: 10, start: 4, end: 10)..caption = 'Hello',
      ],
    );

    final payload = project.toExportPayload();
    expect(payload.files, hasLength(1));
    expect(payload.project['ratio'], '9:16');
    final clips = payload.project['clips'] as List;
    expect(clips[0]['file'], 0);
    expect(clips[1]['file'], 0);
    expect(clips[1]['caption'], 'Hello');
    expect(clips[0]['end'], 4);
    expect(clips[1]['start'], 4);
  });

  test('export payload assigns a new index for a second source', () {
    final project = Project(
      clips: [
        Clip(file: file('/tmp/a.mp4'), length: 3),
        Clip(file: file('/tmp/b.mp4'), length: 5),
      ],
    );
    final payload = project.toExportPayload();
    expect(payload.files.map((item) => item.path), ['/tmp/a.mp4', '/tmp/b.mp4']);
    final clips = payload.project['clips'] as List;
    expect(clips[0]['file'], 0);
    expect(clips[1]['file'], 1);
  });

  test('unknown ratio falls back to 9:16', () {
    final project = Project(ratio: '2:1');
    expect(project.aspectRatio, 9 / 16);
  });
}
