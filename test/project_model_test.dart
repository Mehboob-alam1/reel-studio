import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:reel_studio/features/editor/domain/audio_clip.dart';
import 'package:reel_studio/features/editor/domain/media_clip.dart';
import 'package:reel_studio/features/editor/domain/project.dart';
import 'package:reel_studio/features/editor/domain/text_clip.dart';

void main() {
  XFile file(String path) => XFile(path, name: path.split('/').last);

  test('versioned project json roundtrips clips and captions', () {
    final source = file('/tmp/a.mp4');
    final music = file('/tmp/m.mp3');
    final project = Project(
      ratio: '1:1',
      resolution: '1080p',
      video: [
        MediaClip(
          file: source,
          kind: MediaKind.video,
          sourceLength: 8,
          duration: 4,
        )..transition = TransitionType.crossfade,
      ],
      text: [TextClip(text: 'سلام', duration: 2)],
      music: [
        AudioClip(
          file: music,
          role: AudioRole.music,
          sourceLength: 10,
          duration: 4,
          loop: true,
          duckUnderVoice: true,
        ),
      ],
    );

    final json = project.toJson();
    expect(json['version'], 1);
    expect(json['resolution'], '1080p');
    final restored = Project.fromJson(json, files: project.collectFiles());
    expect(restored.video, hasLength(1));
    expect(restored.video.first.transition, TransitionType.crossfade);
    expect(restored.video.first.motion, 'none');
    expect(restored.text.first.style.preset, 'highlight');
    expect(restored.text.first.text, 'سلام');
    expect(restored.music.first.loop, isTrue);
    expect(restored.duration, 4);
  });

  test('packVideoTrack lays clips end to end', () {
    final project = Project(
      video: [
        MediaClip(
          file: file('/tmp/a.mp4'),
          kind: MediaKind.video,
          sourceLength: 3,
          duration: 3,
          timelineStart: 9,
        ),
        MediaClip(
          file: file('/tmp/b.mp4'),
          kind: MediaKind.video,
          sourceLength: 2,
          duration: 2,
          timelineStart: 1,
        ),
      ],
    );
    project.packVideoTrack();
    expect(project.video[0].timelineStart, 0);
    expect(project.video[1].timelineStart, 2);
    expect(project.duration, 5);
  });

  test('snap pulls to nearby cut points', () {
    expect(Project.snap(1.05, [0, 1, 2], threshold: 0.12), 1);
    expect(Project.snap(1.4, [0, 1, 2], threshold: 0.12), 1.4);
  });

  test('in-memory files with empty paths stay distinct', () {
    final first = XFile.fromData(Uint8List.fromList([1]), name: 'a.png');
    final second = XFile.fromData(Uint8List.fromList([2]), name: 'b.png');
    final project = Project(
      video: [
        MediaClip(file: first, kind: MediaKind.image, sourceLength: 3),
        MediaClip(file: second, kind: MediaKind.image, sourceLength: 3),
      ],
    );
    expect(project.collectFiles(), hasLength(2));
    expect(project.toJson()['video'][1]['file'], 1);
  });
}
