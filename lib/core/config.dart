const apiBase = String.fromEnvironment(
  'API',
  defaultValue: 'http://localhost:8000',
);

const aspectRatios = <String, double>{
  '9:16': 9 / 16,
  '1:1': 1.0,
  '16:9': 16 / 9,
};

const projectVersion = 1;

const exportResolutions = ['720p', '1080p'];

Map<String, (int, int)> outputSizes(String resolution) {
  final scale = resolution == '1080p' ? 1.5 : 1.0;
  return {
    '9:16': ((720 * scale).round(), (1280 * scale).round()),
    '1:1': ((720 * scale).round(), (720 * scale).round()),
    '16:9': ((1280 * scale).round(), (720 * scale).round()),
  };
}
