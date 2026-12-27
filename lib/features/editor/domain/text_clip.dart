import 'caption_style.dart';
import 'ids.dart';

class TextWord {
  const TextWord({required this.text, required this.start, required this.end});

  final String text;
  final double start;
  final double end;

  Map<String, dynamic> toJson() => {'text': text, 'start': start, 'end': end};

  factory TextWord.fromJson(Map<String, dynamic> json) => TextWord(
        text: json['text'] as String,
        start: (json['start'] as num).toDouble(),
        end: (json['end'] as num).toDouble(),
      );
}

class TextClip {
  TextClip({
    String? id,
    required this.text,
    this.timelineStart = 0,
    this.duration = 2,
    CaptionStyle? style,
    List<TextWord>? words,
  })  : id = id ?? newId('text'),
        style = style ?? const CaptionStyle(),
        words = words ?? <TextWord>[];

  final String id;
  String text;
  double timelineStart;
  double duration;
  CaptionStyle style;
  List<TextWord> words;

  TextClip copy() => TextClip(
        id: id,
        text: text,
        timelineStart: timelineStart,
        duration: duration,
        style: style,
        words: [...words],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'timelineStart': timelineStart,
        'duration': duration,
        'style': style.toJson(),
        'words': [for (final word in words) word.toJson()],
      };
}
