class CaptionStyle {
  const CaptionStyle({
    this.font = 'Noto Sans',
    this.color = '#FFFFFF',
    this.highlightColor = '#FFE14A',
    this.position = 'bottom',
    this.fontSize = 48,
    this.wordHighlight = true,
  });

  final String font;
  final String color;
  final String highlightColor;
  final String position;
  final double fontSize;
  final bool wordHighlight;

  CaptionStyle copyWith({
    String? font,
    String? color,
    String? highlightColor,
    String? position,
    double? fontSize,
    bool? wordHighlight,
  }) =>
      CaptionStyle(
        font: font ?? this.font,
        color: color ?? this.color,
        highlightColor: highlightColor ?? this.highlightColor,
        position: position ?? this.position,
        fontSize: fontSize ?? this.fontSize,
        wordHighlight: wordHighlight ?? this.wordHighlight,
      );

  Map<String, dynamic> toJson() => {
        'font': font,
        'color': color,
        'highlightColor': highlightColor,
        'position': position,
        'fontSize': fontSize,
        'wordHighlight': wordHighlight,
      };

  factory CaptionStyle.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const CaptionStyle();
    return CaptionStyle(
      font: json['font'] as String? ?? 'Noto Sans',
      color: json['color'] as String? ?? '#FFFFFF',
      highlightColor: json['highlightColor'] as String? ?? '#FFE14A',
      position: json['position'] as String? ?? 'bottom',
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 48,
      wordHighlight: json['wordHighlight'] as bool? ?? true,
    );
  }
}

const captionFonts = ['Noto Sans', 'Noto Nastaliq Urdu', 'Noto Naskh Arabic'];
const captionPositions = ['top', 'center', 'bottom'];
